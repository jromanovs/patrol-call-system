# #179: the screen of calls. Its links keep the filter of the page address,
# so that both views, the panel of a call and a reload show the same choice;
# its words tell what is chosen.
module CallScreenHelper
  # Calls by day are drawn for a period of up to about three months.
  DAYS = 92

  # A value that is not there, or cannot be calculated.
  def dash = "-"

  # CALC-02: an average in minutes with one decimal.
  def average_minutes(value) = value ? t("common.minutes", count: decimal(value)) : dash

  # CALC-03: a share in percent with one decimal.
  def share_words(share) = share ? "#{decimal(share)} %" : dash

  # The length of a bar: its value as a share of the largest, 0 to 100.
  def share_of(value, most) = value && most.to_f.positive? ? (value * 100.0 / most).round(1) : 0

  # The same figure of as many days just before the period.
  def before_words(value) = t("calls.summary.before", count: @filter.days.count, value:)

  # A mark of a row: an arrival far from the site, an acceptance after the
  # last reminder (CRW-06, CRW-09).
  def call_mark_words(call)
    position = call.arrival_position
    # #248: the distance stays with its unit where the row is narrow.
    if position&.far? then t("calls.line.far_html", distance: tag.span(distance_words(position.distance), class: "nowrap"))
    elsif call.accepted_late? then t("calls.line.late")
    end
  end

  # DSP-02: the steps of a call with their times and who made each.
  # HND-06: a call that follows its handovers has the partner's steps in
  # place of those of an own car, in the order of their times.
  def call_steps(call)
    handovers = call.handovers.sent.includes(:partner, :sent_by)
    steps = [ [ call.received_at, received_words(call) ] ]
    steps.concat(own_steps(call)) if call.patrol_car || handovers.none?(&:dispatched_at)
    steps << [ call.reported_at, reported_words(call) ] if call.reported? && call.reported_by
    handovers.each { |handover| steps.concat(handover_steps(handover)) }
    steps << [ call.closed_at, closed_words(call) ] if call.closed_at
    steps.sort_by(&:first)
  end

  def own_steps(call)
    car = call.serving
    [ ([ call.dispatched_at, sent_words(call, car) ] if call.dispatched_at),
      ([ call.accepted_at, t("calls.panel_steps.accepted", car:) ] if call.accepted_at),
      ([ call.arrived_at, t("calls.panel_steps.arrived") ] if call.arrived_at) ].compact
  end

  # HND-06: what the partner told of each step, with what its rules return.
  def handover_steps(handover)
    partner = handover.partner.name
    car = handover.call_sign
    distance = handover.arrival_position&.dig("distance")
    [ [ handover.offered_at, handed_over_words(handover) ],
      [ handover.accepted_at, t("calls.panel_steps.partner_accepted", partner:) ],
      [ handover.dispatched_at, partner_sent_words(handover) ],
      [ handover.crew_accepted_at, t("calls.panel_steps.accepted", car: car || partner) ],
      [ handover.arrived_at, distance ? t("calls.panel_steps.arrived_from", metres: distance) : t("calls.panel_steps.arrived") ],
      [ handover.completed_at, partner_closed_words(handover) ],
      [ handover.ended_at, t("calls.panel_steps.partner_#{handover.status}", partner:, default: "") ] ]
      .select { |time, words| time && words.present? }
  end

  def partner_sent_words(handover)
    partner = handover.partner.name
    return t("calls.panel_steps.partner_sent", partner:, car: handover.call_sign) if handover.call_sign

    t("calls.panel_steps.partner_sent_car", partner:)
  end

  def handed_over_words(handover)
    partner = handover.partner.name
    return t("calls.panel_steps.handed_over_by", partner:, name: handover.sent_by.name) if handover.sent_by

    t("calls.panel_steps.handed_over", partner:)
  end

  def partner_closed_words(handover)
    outcome = handover.contractor_outcome
    return t("calls.panel_steps.partner_closed", partner: handover.partner.name) unless outcome

    t("calls.panel_steps.closed_by", name: handover.partner.name, outcome: enum_name(Call, :outcome, outcome))
  end

  # The time of a step, with its day when that is not the day of the call.
  def step_time(call, time) = time.to_date == call.received_at.to_date ? l(time, format: "%H:%M") : l(time)
  # The address of the list with the filter of this page, changed; a change
  # to nil drops a criterion.
  def list_path(changes = {}) = calls_path(chosen.merge(changes.stringify_keys).compact_blank)

  # EXP-01: the call-outs of partners are the third view.
  def view_links
    [ [ t("calls.index.list"), list_path, !summary? ], [ t("calls.index.summary"), list_path(view: "summary"), summary? ],
      [ t("calls.index.partners"), call_outs_path, false ] ]
  end

  # The links that stay in the view: the tags of the filter and its clearing.
  def view_path(changes = {}) = list_path(changes.merge(view: ("summary" if summary?)))

  def clear_path = calls_path(view: ("summary" if summary?))

  # A row opens its call in the panel; the list stays on its page.
  def row_path(call) = list_path(page: params[:page], call: call.id)

  def close_panel_path = list_path(page: params[:page])

  def page_path(number) = list_path(page: (number if number > 1))

  # SRT-01: the first click on a column sorts it A to Z, or the oldest first.
  def column_link(label, column)
    current = @filter.sort.presence || default_sort
    shown = @filter.direction.presence || (current == default_sort ? "desc" : "asc")
    link_to label, list_path(sort: column, direction: current == column && shown == "asc" ? "desc" : "asc")
  end

  # Rows grouped by the day they were received stand under a heading of it,
  # as long as they are in the order of their time.
  def by_time? = @filter.sort.blank? || @filter.sort == default_sort

  def row_time(call) = by_time? ? l(call.received_at, format: "%H:%M") : l(call.received_at)

  def day_heading(day, count) = t("calls.index.day", name: l(day, format: "%A"), day: l(day), count:)

  # The pages around the current one, the first and the last; a gap between.
  def pager_pages(page, pages)
    shown = ([ 1, pages ] + ((page - 2)..(page + 2)).to_a).select { |number| number.between?(1, pages) }.uniq.sort
    shown.each_cons(2).flat_map { |number, after| after - number > 1 ? [ number, :gap ] : [ number ] } + [ shown.last ]
  end

  # Each filter of the search and of Filters that is set, by its words, with
  # the address of the page without it.
  def chosen_tags
    tags = []
    tags << [ t("calls.index.tags.q", value: @filter.q), view_path(q: nil) ] if @filter.q.present?
    CallFilter::LISTS.each do |name|
      values = @filter.public_send(name)
      tags << [ "#{t("calls.index.groups.#{name}")}: #{values.map { |value| choice_name(name, value) }.join(', ')}",
                view_path(name => nil) ] if values.any?
    end
    tags + one_of_tags
  end

  def filters_set = CallFilter::LISTS.count { |name| @filter.public_send(name).any? }

  def filters_cleared? = chosen.except("sort", "direction").empty?

  # EXT-07: where a call came from, said only when neither a dispatcher nor a
  # crew raised it: a crew's SOS names its crew already.
  def call_from_words(call)
    case call.origin
    when "system" then t("calls.line.from_system")
    when "partner" then t("calls.line.from_partner")
    end
  end

  # The choices of a group of Filters by their names.
  def filter_choices(name)
    case name
    when :priority then enum_options(Call, :priority, CallFilter::URGENCY)
    when :kind then call_kinds
    when :origin then enum_options(Call, :origin)
    when :district then enum_options(GuardedSite, :district)
    when :outcome then enum_options(Call, :outcome)
    end
  end

  def chosen_period = CallFilter::PERIODS.key?(@filter.period) ? @filter.period : "chosen"

  def count_words(count)
    days = @filter.days if @filter.errors.empty?
    [ t("calls.index.count", count:), (days_words(days) if days) ].compact.join(", ")
  end

  def days_words(days) = days.first == days.last ? l(days.first) : t("calls.index.days", from: l(days.first), to: l(days.last))

  # FLT-03: what was looked for, as the tags and the chips of the line name it.
  def looked_for
    parts = chosen_tags.map(&:first)
    parts << t("calls.index.tags.period", value: period_words)
    parts << t("calls.index.tags.status", value: state_words) if @filter.status.present?
    t("calls.index.looked_for", parts: parts.join("; "))
  end

  # FLT-03: the next wider period; beyond 30 days, every call since the first.
  def wider_period
    case @filter.period
    when "today" then [ t("calls.index.periods.7"), list_path(period: "7") ]
    when "7" then [ t("calls.index.periods.30"), list_path(period: "30") ]
    else
      first = @filter.first_day
      days = @filter.days
      return if days.nil? || days.first <= first

      [ t("calls.index.since", day: l(first)),
        list_path(period: nil, from: first.iso8601, to: Time.zone.today.iso8601) ]
    end
  end

  # #183: what is going on now, whatever the filter, each part with its list.
  def now_parts
    serving = PatrolCar.where.not(status: :out_of_service)
    in_service = serving.count
    { open: [ Call.where(status: Call::ACTIVE).count, calls_path(status: CallFilter::OPEN) ],
      waiting: [ Call.pending.count, calls_path(status: "pending") ],
      free: [ serving.available.count, patrol_cars_path(status: "available") ],
      out: [ PatrolCar.out_of_service.count, patrol_cars_path(status: "out_of_service") ],
      reports: [ Call.on_scene.where.not(reported_at: nil).count, root_path ] }
      .map { |part, (count, path)| [ t("calls.now.#{part}", count:, serving: in_service), path ] }
  end

  # #183: the period as long just before and just after; none after today.
  def period_steps
    days = @filter.days if @filter.errors.empty?
    return [] unless days

    length = days.count
    [ [ t("calls.period_step.before", count: length), step_path(days.first - length, days.first - 1) ],
      [ t("calls.period_step.after", count: length), (step_path(days.last + 1, days.last + length) if days.last < Time.zone.today) ] ]
  end

  # #183: the calls older than they are kept for (BR-23), which may be deleted.
  def calls_past_keeping = Call.where.not(status: Call::ACTIVE).where(received_at: ...Setting.current.calls_kept_from.beginning_of_day).count

  # HND-03: the partner a call was taken from, and the number of its site there.
  def partner_words(call)
    partner = call.handover_taken&.partner&.name
    number = call.partner_site_number
    number ? t("calls.handovers.partner_with_site", partner:, site: number) : partner
  end

  # #296: alone, on the board and the crew screen, the words say the preposition;
  # in the panel the label of the row says it.
  def from_partner_words(call) = t("calls.handovers.from", partner: partner_words(call))

  # HND-01, HND-03: to whom or from whom, where it stands and since when.
  def handover_words(handover)
    time = [ handover.ended_at, handover.completed_at, handover.arrived_at, handover.accepted_at, handover.offered_at ].compact.first
    t("calls.handovers.#{handover.direction}", partner: handover.partner.name,
                                               status: enum_name(Handover, :status, handover.status).downcase_first,
                                               time: l(time, format: "%H:%M"))
  end

  # EXT-07: where a call came from; for an external system also its name and
  # its number of the alarm.
  def origin_words(call)
    origin = enum_name(Call, :origin, call.origin)
    return origin unless call.from_system?

    t("calls.panel.from_system", origin:, name: call.external_system.name, number: call.external_id)
  end

  private

  def step_path(first, last) = list_path(view: "summary", period: nil, from: first.iso8601, to: last.iso8601)

  def received_words(call)
    return t("calls.panel_steps.received", name: call.registered_by.name) if call.registered_by

    # BR-24: a call from an external system or a partner has nobody who registered it.
    case call.origin
    when "system" then t("calls.panel_steps.received_system")
    when "partner" then t("calls.panel_steps.received_partner")
    else t("calls.panel_steps.received_from", car: call.raised_by.call_sign)
    end
  end

  # EXT-06: the car of a call from an external system that nobody sent was
  # sent by the setting.
  def sent_words(call, car)
    if call.dispatched_by then t("calls.panel_steps.sent_by", car:, name: call.dispatched_by.name)
    elsif call.from_system? then t("calls.panel_steps.sent_automatically", car:)
    else t("calls.panel_steps.sent", car:)
    end
  end

  def reported_words(call)
    t("calls.panel_steps.reported", name: call.reported_by&.name, outcome: enum_name(Call, :outcome, call.reported_outcome))
  end

  def closed_words(call)
    outcome = enum_name(Call, :outcome, call.outcome) if call.outcome
    kind = call.closed? ? "closed" : "cancelled"
    return t("calls.panel_steps.#{kind}_by", name: call.closed_by.name, outcome:) if call.closed_by

    t("calls.panel_steps.#{kind}", outcome:)
  end

  def choice_name(name, value) = filter_choices(name).to_h(&:reverse).fetch(value, value)

  def one_of_tags
    tags = []
    if @filter.site_id && (site = GuardedSite.find_by(id: @filter.site_id))
      tags << [ t("calls.index.tags.site", value: site.name), view_path(site_id: nil) ]
    end
    if @filter.car_id && (car = PatrolCar.find_by(id: @filter.car_id))
      tags << [ t("calls.index.tags.car", value: car.call_sign), view_path(car_id: nil) ]
    end
    tags
  end

  def period_words
    return t("calls.index.periods.#{@filter.period}") if CallFilter::PERIODS.key?(@filter.period)

    @filter.days ? days_words(@filter.days) : t("calls.index.periods.all")
  end

  def state_words
    return t("calls.index.states.open") if @filter.status == CallFilter::OPEN

    Call.statuses.key?(@filter.status) ? enum_name(Call, :status, @filter.status) : @filter.status
  end
end
