# DSP-05: a mark on the map — a site with its most urgent active call, the
# place of a crew's SOS, which has no site (BR-21), or the place of a call
# taken from a partner, which has the partner's site instead (HND-03).
MapMarker = Data.define(:site, :call) do
  # The sites given, each with the active call that comes first on the board.
  def self.for(sites)
    calls = Call.on_board.includes(:patrol_car, :step_positions).where(guarded_site: sites).group_by(&:guarded_site_id)
    sites.map { |site| new(site:, call: calls[site.id]&.first) }
  end

  # The places of the crews that ask for help among the calls given; a
  # signal without a place has no mark.
  def self.sos(calls) = calls.grep(SosCall).select(&:placed?).map { |call| new(site: nil, call:) }

  # #278: the calls taken from a partner among the calls given, at the place
  # the partner gave; one that names a site of ours is marked with that site.
  def self.partner(calls) = calls.select { |call| call.from_partner? && !call.guarded_site && call.latitude }.map { |call| new(site: nil, call:) }

  # #168: the sign of a mark for where the car of its call is: the call waits
  # for a car, a car is sent or on the way, a car is on site, or something is
  # not normal: a car sent and not accepted, or arrived far from the site.
  SIGNS = { "waiting" => "waiting", "sent" => "going", "on-the-way" => "going", "on-site" => "there",
            "no-position" => "there", "unanswered" => "odd", "far" => "odd" }.freeze

  # What the mark stands for and is named after in the page.
  def subject = site || call

  def kind = ("sos" if sos?)

  def sos? = call.is_a?(SosCall)

  # #278: what tells the mark of a partner's site from the sites of ours.
  def origin = ("partner" if !site && call&.from_partner?)

  def priority = call&.priority || "none"

  # What stands beside the mark: the number of the site (#167), the crew
  # that asks for help, or the partner's number of its site when its rules
  # give it, else the street of the address it gave (BR-27).
  def number
    return site.number if site
    return "#{I18n.t('common.sos')} \u00b7 #{call.raised_by.call_sign}" if sos?

    call.partner_site_number || call.partner_given["address_text"].to_s.split(",").first
  end

  def sign = SIGNS[arrival]

  # #168: how long a call that waits for a car has waited, beside its number.
  def wait = (I18n.t("common.minutes", count: call.waiting_minutes) if call&.pending?)

  # #208: since when the call waits, so that the page counts the minutes on.
  def waiting_since = (call.received_at.iso8601 if call&.pending?)

  def arrival = call&.arrival

  # The marker's name says what its colour and signs show; the priority
  # stands inside the sentence, so its name begins with a small letter.
  def label
    return site.name unless call
    return I18n.t("models.map_marker.sos", car: call.raised_by.call_sign, state:) if sos?
    return I18n.t("models.map_marker.site", site: site.name, state:, priority: priority_words) if site

    I18n.t("models.map_marker.partner", site: call.place, partner: call.handover_taken&.partner&.name, state:,
                                        priority: priority_words)
  end

  def priority_words = I18n.t("enums.call.priority.#{call.priority}").downcase_first

  # Where the car of the call is, in the words of the legend, inside a
  # sentence. A crew's SOS has no site to be far from (BR-21).
  def state
    return I18n.t("models.map_marker.far_from_signal", metres: StepPosition::FAR) if arrival == "far" && sos?

    I18n.t("maps.arrivals.#{arrival}", minutes: Call::REMINDERS, metres: StepPosition::FAR).downcase_first
  end

  # Longitude first, as the map takes it.
  def position
    place = site ? site.address : call
    [ place.longitude.to_f, place.latitude.to_f ]
  end
end
