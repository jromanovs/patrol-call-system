module BoardHelper
  # DSP-05: the legend as the user left it, closed unless they opened it. The
  # browser keeps the choice in a cookie, so the page is drawn that way from
  # the start; only this value is taken.
  CHOICES = { "legend" => "open" }.freeze

  # The choices as data attributes of the html element, which a refresh of
  # the page leaves alone.
  def board_choices
    CHOICES.filter_map { |choice, value| [ choice.underscore, value ] if cookies["board_#{choice}"] == value }.to_h
  end

  # DYN-03: minutes inside a sentence, which the waiting controller counts on
  # from the time given.
  def counted_minutes(count, since)
    # #248: the minutes stay with their number where the row is narrow.
    tag.span(t("common.minutes", count:), class: "nowrap", data: { waiting_target: "minutes", received_at: since.iso8601 })
  end

  # The id of the mark a call has on the map: its site's, or a crew's SOS its own.
  def call_mark(call) = dom_id(call.guarded_site || call, :map)

  # DYN-10, BR-21: what the look of a call follows.
  def call_classes(call)
    { critical: call.critical?, fresh: call.critical? && call.fresh?, sos: call.is_a?(SosCall) }.select { |_, held| held }.keys
  end

  # #167: the number of a site before its name; a crew's SOS has none.
  def site_number(site) = (tag.span(site.number, class: "site-number") if site)

  # #293: what a call is, and its detail when it has one.
  def call_words(call) = [ call.summary, call.detail ].compact_blank.join(", ")

  # The priority as the first words of a line.
  def priority_words(call) = t("board.priority", priority: enum_name(Call, :priority, call.priority))

  # What identifies the place of a call beside its name; for a partner's site
  # as far as its rules give it, none when nothing is left (#287).
  def call_place_detail(call)
    site = call.guarded_site
    return "#{site.contract_number} · #{site.address.full_address}" if site
    return call.place_detail unless call.from_partner?

    [ call.partner_given["contract_number"], call.place_detail ].compact_blank.join(" · ").presence
  end

  # #199: the level of a call that waits for a car, and what the browser
  # needs to move it on as the minutes pass (DYN-03); nothing for a call that
  # has its car.
  def wait_data(call, setting)
    level = call.wait_level(setting)
    return {} if level.nil?

    { waiting_target: "level", wait_level: level, warn_after: setting.warn_minutes,
      overdue_after: setting.overdue_minutes, received_at: call.received_at.iso8601 }
  end

  # #178: who reported what and when, the note, and where the car is now when
  # it serves another call. BR-31, #299: the outcome of a call without a car
  # of ours is the partner's, which has no car of ours to send elsewhere.
  def report_words(call)
    car = call.patrol_car
    sentences = [ t("board.row.reported", car: call.serving, time: l(call.reported_at, format: "%H:%M"),
                                          outcome: enum_name(Call, :outcome, call.reported_outcome)), call.reported_note ]
    serves = car&.active_call
    sentences << t("board.row.car_now", car: car.call_sign, place: serves.place) if serves && serves != call
    sentences.compact.map { |sentence| sentence.strip.delete_suffix(".") }.join(". ")
  end

  # #166: the free car a call that waits is offered, with its distance in a
  # straight line when its place is known.
  def offer_words(offer)
    return t("dispatches.new.no_cars") if offer.nil?

    car = tag.strong(offer.car.call_sign)
    return t("board.lead.unplaced_html", car:) if offer.metres.nil?

    t("board.lead.nearest_html", car:, distance: distance_words(offer.metres))
  end

  # #174: what a site offered in the form of a new call carries: the car it
  # would be offered, and its place and that car's for the map, longitude first.
  def site_option(site, positions)
    offer = OfferedCar.for(AlarmCall.new(guarded_site: site), positions)
    place = ->(at) { [ at.longitude.to_f, at.latitude.to_f ].to_json }
    { site: site.id, car: offer&.car&.id, car_sign: offer&.car&.call_sign, place: place.(site.address),
      from: (place.(offer.position) if offer&.position) }
  end
end
