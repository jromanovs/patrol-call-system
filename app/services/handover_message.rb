# HND-01, HND-03, BR-27: the message that hands a call over, and the call the
# contractor's installation makes of it. What a handover gives is never wider
# than what the rules of the partner say, nor, for a call handed over
# further, than what came with it.
module HandoverMessage
  KINDS = { "AlarmCall" => "alarm", "ClientCall" => "client" }.freeze

  # HND-09: the kinds of message about a handover an installation takes.
  TYPES = [ "handover.offered", "handover.withdrawn", "handover.photo", "handover.forwarded", "handover.result",
            *Handover::STEPS ].freeze

  module_function

  def take(partner, type, data)
    case type
    when "handover.offered" then receive(partner, data)
    when "handover.withdrawn" then withdrawn(partner, data)
    when "handover.photo" then photo(partner, data)
    when "handover.forwarded", "handover.result" then note(partner, type, data)
    else step(partner, type, data)
    end
  end

  def offer(handover)
    call = handover.call
    partner = handover.partner
    message = { "number" => handover.number, "parent" => handover.parent&.number, "received_at" => call.received_at.iso8601,
                "kind" => KINDS.fetch(call.type), "priority" => call.priority, **place(call, partner) }
    message.merge!(call_fields(call, partner.shared_fields))
    message.compact
  end

  # The address and coordinates always; the site as the rules give it.
  def place(call, partner)
    site = call.guarded_site
    return further(call, partner) unless site

    message = { "address_text" => site.address.full_address, "latitude" => site.address.latitude.to_s,
                "longitude" => site.address.longitude.to_s, "details" => partner.details_of(site) }
    message["site_ref"] = site.number if partner.site_list? && partner.site_shares.exists?(guarded_site: site)
    message
  end

  def further(call, partner)
    given = call.site_copy || call.partner_site.details.merge("address_text" => call.partner_site.address_text)
    { "address_text" => given["address_text"], "latitude" => call.latitude.to_s, "longitude" => call.longitude.to_s,
      "details" => given.slice(*partner.detail_keys) }
  end

  def call_fields(call, ticks)
    fields = {}
    fields["alarm_type"] = call.alarm_type if call.is_a?(AlarmCall)
    fields["zone"] = call.sensor_zone if call.is_a?(AlarmCall) && ticks.include?("zone")
    if ticks.include?("description_and_caller")
      fields["description"] = call.description
      fields.merge!(call.slice(:caller_name, :caller_phone)) if call.is_a?(ClientCall)
    end
    fields["dispatcher"] = call.registered_by&.name if ticks.include?("company_and_dispatcher")
    fields
  end

  # HND-05, BR-31: a step the contractor told, on the principal's record, and
  # the call follows it.
  def step(partner, type, data)
    handover = partner.handovers.sent.find_by(number: data["number"].to_s) or return :unprocessable_content
    handover.update!(step_changes(handover, type, data))
    handover.call.follow_handovers
    offer_outcome(handover) if handover.completed?
    :ok
  end

  # HND-06: with each step what the contractor's rules return.
  def step_changes(handover, type, data)
    now = Time.current
    accepted = handover.offered? ? { status: :accepted, accepted_at: now } : {}
    { "handover.accepted" => accepted,
      "handover.dispatched" => accepted.merge(dispatched_at: now, **data.slice("call_sign", "crew_names").symbolize_keys),
      "handover.crew_accepted" => { crew_accepted_at: now },
      "handover.arrived" => { status: :on_scene, arrived_at: now, arrival_position: position_of(handover, data["arrival_position"]) },
      "handover.completed" => completed_changes(handover, data).merge(completed_at: now),
      "handover.rejected" => { status: :rejected, ended_at: now, reason: data["reason"].to_s.presence } }.fetch(type)
  end

  # #291: another installation may keep a longer note than this one does; its
  # message is taken with the note cut to the limit of a report, not refused.
  def completed_changes(handover, data)
    outcome = data["outcome"].to_s.presence_in(Call.outcomes.keys)
    { status: :completed, contractor_outcome: outcome, contractor_note: data["note"].to_s.truncate(1000, omission: "…").presence,
      closing_position: position_of(handover, data["closing_position"]), track: (data["track"] if data["track"].is_a?(Array)) }
  end

  # A position the contractor's crew gave, with its distance from the site.
  def position_of(handover, given)
    return unless given.is_a?(Hash)

    found = StepPosition.reported(given.symbolize_keys, handover.call.destination)
    found.stringify_keys.compact if found[:latitude]
  end

  # BR-31: a call that has no own car is closed with the contractor's
  # outcome offered, as a crew's report offers its own (#178).
  def offer_outcome(handover)
    call = handover.call
    outcome = handover.contractor_outcome
    return if call.patrol_car || !call.on_scene? || !call.outcome_choices.include?(outcome)

    call.update!(reported_outcome: outcome, reported_note: handover.contractor_note, reported_at: Time.current)
  end

  # HND-10: a copy of a photo of the contractor's crew, checked as a photo of
  # our own (BR-19).
  def photo(partner, data)
    handover = partner.handovers.sent.find_by(number: data["number"].to_s) or return :unprocessable_content
    file = Base64.strict_decode64(data["file"].to_s)
    type = data["content_type"].to_s
    handover.call.photos.create!(handover:, image: { io: StringIO.new(file), filename: "photo#{CallPhoto::EXTENSIONS[type]}",
                                                     content_type: type })
    :ok
  rescue ArgumentError
    :unprocessable_content
  end

  # HND-14, HND-15: the further company the contractor handed the call over
  # to, and the result the partner marked; neither changes a status.
  def note(partner, type, data)
    handover = partner.handovers.find_by(number: data["number"].to_s) or return :unprocessable_content
    if type == "handover.forwarded"
      handover.update!(forwarded_to: data["forwarded_to"].to_s.presence)
    else
      handover.update!(partner_result: data["result"].to_s.presence)
    end
    :ok
  end

  # HND-07: the principal withdrew; the contractor's call is cancelled and its
  # car is free.
  def withdrawn(partner, data)
    handover = partner.handovers.received.find_by(number: data["number"].to_s) or return :unprocessable_content
    to = handover.withdrawal or return :unprocessable_content
    handover.update!(status: to, ended_at: Time.current, reason: data["reason"].to_s.presence)
    CallStep.new(handover.call, nil).cancel(data["reason"]) if handover.call.status.in?(Call::ACTIVE)
    :ok
  end

  # HND-03, HND-04: the call of the contractor, as an answer to the message.
  def receive(partner, data)
    return :forbidden unless partner.accepts_calls?
    return :ok if partner.handovers.received.exists?(number: data["number"].to_s)

    site = partner.partner_sites.find_by(site_ref: data["site_ref"].to_s) if data["site_ref"]
    return :unprocessable_content if partner.site_list? && site.nil?

    Handover.transaction do
      call = new_call(data, site)
      Handover.create!(call:, partner:, direction: :received, number: data["number"].to_s)
    end
    :ok
  end

  def new_call(data, site)
    kind = data["kind"] == "client" ? ClientCall : AlarmCall
    own = kind == AlarmCall ? { alarm_type: data["alarm_type"], sensor_zone: data["zone"] } : data.slice("caller_name", "caller_phone")
    kind.create!(origin: :partner, priority: data["priority"], description: data["description"], **where(data, site), **own,
                 received_at: [ Time.zone.parse(data["received_at"].to_s) || Time.current, Time.current ].min)
  end

  # By site list the partner's site; by occurrence a copy of what came.
  def where(data, site)
    return { partner_site: site, latitude: site.latitude, longitude: site.longitude } if site

    { site_copy: { "address_text" => data["address_text"], **data["details"].to_h.slice(*PartnerSite::DETAILS) },
      latitude: data["latitude"], longitude: data["longitude"] }
  end
end
