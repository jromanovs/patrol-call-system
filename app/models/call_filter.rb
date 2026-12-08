# FLT-01 ... FLT-03, SRT-01: the calls that match the chosen criteria, in the
# chosen order; equal values follow the received time, newest first. #179:
# priority, kind, origin (BR-24), district and outcome take one value or several.
class CallFilter
  include ActiveModel::Model
  include ActiveModel::Attributes

  KINDS = { "alarm" => "AlarmCall", "client" => "ClientCall", "sos" => "SosCall" }.freeze
  SORTS = %w[ received_at priority site type status car outcome time response ].freeze
  URGENCY = %w[ critical high normal low ].freeze
  LISTS = %i[ priority kind origin district outcome ].freeze
  # #179: the periods of the screen of calls, in days up to today.
  PERIODS = { "today" => 1, "7" => 7, "30" => 30 }.freeze
  # The state Open stands for every status of an active call.
  OPEN = "open".freeze

  attribute :q, :string
  attribute :status, :string
  LISTS.each { |name| attribute name }
  attribute :site_id, :integer
  attribute :car_id, :integer
  attribute :period, :string
  attribute :from, :date
  attribute :to, :date
  attribute :sort, :string
  attribute :direction, :string

  validate :period_in_order

  LISTS.each { |name| define_method(name) { Array(super()).compact_blank.map(&:to_s) } }

  def results = ordered(selected.includes(:patrol_car, :guarded_site, :backups, :step_positions, :raised_by))

  # The matching calls in no order, for counting (CALC-01 ... CALC-04).
  def selected
    calls = Call.where(plain_criteria)
    calls = calls.joins(:guarded_site).where(guarded_sites: { district: }) if district.any?
    calls = calls.where(received_at: days.first.beginning_of_day..days.last.end_of_day) if days
    q.to_s.strip.length >= 2 ? matching(calls) : calls
  end

  def short_text? = q.present? && q.strip.length < 2

  def active? = [ q, status, *LISTS.map { |name| public_send(name) }, site_id, car_id, from, to ].any?(&:present?)

  # The days of the period, whole days in Riga time: a period of the screen
  # counts back from today; no period when its start is after its end
  # (FLT-02). An open end is the first or the last call.
  def days
    return Time.zone.today.then { |today| (today - (PERIODS[period] - 1))..today } if PERIODS.key?(period)
    return if (from.nil? && to.nil?) || (from && to && from > to)

    (from || first_day)..(to || Time.zone.today)
  end

  # The same choice over as many days just before (#179).
  def previous
    return unless (range = days)

    length = range.count
    dup.tap do |earlier|
      earlier.period = nil
      earlier.from = range.first - length
      earlier.to = range.first - 1
    end
  end

  def first_day = Call.minimum(:received_at)&.to_date || Time.zone.today

  private

  def plain_criteria
    { status: statuses, priority: priority.presence, type: kind.filter_map { |name| KINDS[name] }.presence,
      origin: origin.presence, outcome: outcome.presence, guarded_site_id: site_id, patrol_car_id: car_id }.compact_blank
  end

  def statuses = status == OPEN ? Call::ACTIVE : status

  # A call at a site is found by the site, its number (#167), its contract
  # or the caller; a crew's SOS, which has no site, by the car that raised it
  # (BR-21).
  def matching(calls)
    pattern = "%#{Call.sanitize_sql_like(q.strip)}%"
    calls.left_joins(:guarded_site).joins("LEFT JOIN patrol_cars raisers ON raisers.id = calls.raised_by_id")
         .where(<<~SQL.squish, pattern:)
           lower(unaccent(concat_ws(' ', guarded_sites.number, guarded_sites.name, guarded_sites.contract_number, calls.caller_name,
             raisers.call_sign))) LIKE lower(unaccent(:pattern))
         SQL
  end

  def ordered(calls)
    column = SORTS.include?(sort) ? sort : "received_at"
    sorted(calls, column, way(column)).order(received_at: :desc, id: :desc)
  end

  # The received time starts newest first; every other column A to Z.
  def way(column)
    return direction.to_sym if %w[ asc desc ].include?(direction)

    column == "received_at" ? :desc : :asc
  end

  def sorted(calls, column, way)
    case column
    when "received_at" then calls.order(received_at: way)
    when "priority" then calls.in_order_of(:priority, way == :asc ? URGENCY : URGENCY.reverse)
    when "site" then calls.left_joins(:guarded_site).order(GuardedSite.arel_table[:name].public_send(way).nulls_last)
    when "car" then calls.left_joins(:patrol_car).order(PatrolCar.arel_table[:call_sign].public_send(way).nulls_last)
    when "type" then by_kind(calls, way)
    when "time", "response" then calls.order(span(column).public_send(way).nulls_last)
    else by_name(calls, column, way)
    end
  end

  # 2.10: the handling time runs until now for an active call; the response
  # time is empty until the crew arrives.
  def span(column)
    table = Call.arel_table
    finish = if column == "time"
      Arel::Nodes::NamedFunction.new("COALESCE", [ table[:closed_at], Arel::Nodes.build_quoted(Time.current) ])
    else
      Arel.sql(Call::FIRST_ARRIVAL)
    end
    Arel::Nodes::Subtraction.new(finish, table[:received_at])
  end

  # The kinds follow the alphabet of their names in the language in use.
  def by_kind(calls, way)
    kinds = KINDS.sort_by { |kind, _| I18n.t("calls.kinds.#{kind}") }.map(&:last)
    calls.in_order_of(:type, way == :asc ? kinds : kinds.reverse)
  end

  # Status and outcome follow the alphabet of their names; a call without an
  # outcome comes last.
  def by_name(calls, column, way)
    names = Call.public_send(column.pluralize).keys.sort_by { |value| I18n.t("enums.call.#{column}.#{value}") }
    calls.in_order_of(column.to_sym, way == :asc ? names : names.reverse, filter: false)
  end

  def period_in_order
    errors.add(:base, :period_reversed) if !PERIODS.key?(period) && from && to && from > to
  end
end
