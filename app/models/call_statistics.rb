# CALC-01 … CALC-04 over the calls it is given, usually those of a
# CallFilter. A value that cannot be calculated is nil and shown as "—".
class CallStatistics
  include ActiveModel::Validations

  TOPS = 1..50
  DEFAULT_TOP = 5
  MINUTES = Arel.sql("EXTRACT(EPOCH FROM #{Call::FIRST_ARRIVAL} - calls.received_at) / 60")
  ACCEPTANCE = Arel.sql("EXTRACT(EPOCH FROM calls.accepted_at - calls.dispatched_at) / 60")
  OWN = Arel.sql("EXTRACT(EPOCH FROM calls.arrived_at - calls.received_at) / 60")
  FURTHER = Arel.sql("EXTRACT(EPOCH FROM backups.arrived_at - calls.received_at) / 60")
  # #179: the day a call was received, in the time zone of the application;
  # the times are kept in UTC.
  DAY = [ "UTC", Time.zone.tzinfo.identifier ].inject(Call.arel_table[:received_at]) do |time, zone|
    Arel::Nodes::NamedFunction.new("timezone", [ Arel::Nodes.build_quoted(zone), time ])
  end.then { |time| Arel::Nodes::NamedFunction.new("date", [ time ]) }

  FalseAlarms = Data.define(:count, :closed) do
    def share = closed.zero? ? nil : (count * 100.0 / closed).round(1)
  end

  validate :top_in_range

  # CALC-01: a filter without a period counts the current month in Riga time.
  def self.with_period(criteria)
    return criteria if criteria.key?("from") || criteria.key?("to")

    month = Time.zone.today.all_month
    criteria.merge("from" => month.first.iso8601, "to" => month.last.iso8601)
  end

  def initialize(calls, top: nil)
    @calls = calls
    @top = top.blank? ? DEFAULT_TOP : Integer(top.to_s, 10, exception: false)
  end

  def total = @calls.count

  # #246: the states in the order of the life of a call, as Call declares them.
  def by_status = counted(:status, Call.statuses.keys)

  def by_outcome = counted(:outcome, Call.outcomes.keys.sort_by { |value| I18n.t("enums.call.outcome.#{value}") })

  # #178: the closed calls the dispatcher closed on a report of the crew, and
  # those of them closed with another outcome than reported.
  def by_report
    reported = @calls.where(status: :closed).where.not(reported_at: nil)
    { on_report: reported.count, changed: reported.where("calls.outcome <> calls.reported_outcome").count }
  end

  def arrivals = arrived.count

  def response = minutes(arrived.average(MINUTES))

  # CALC-02, 2.10: the accepted calls and the time from sending to acceptance.
  def acceptances = accepted.count

  def acceptance = minutes(accepted.average(ACCEPTANCE))

  # #179: the calls accepted only after the last reminder (CRW-06).
  def late_acceptances = accepted.where("calls.accepted_at - calls.dispatched_at >= make_interval(mins => ?)", Call::REMINDERS).count

  # #179: the number of calls of each day that has any.
  def by_day = @calls.group(DAY).count

  # Each priority, critical first, with the number of arrivals and their average.
  def response_by_priority
    counts, averages = per(:priority)
    CallFilter::URGENCY.map { |priority| [ priority, counts.fetch(priority, 0), minutes(averages[priority]) ] }
  end

  # Every car with the number of its own arrivals, as the own car of a call
  # or as a further car (BR-22), and their average from the receipt of the call.
  def response_by_car
    arrivals = car_arrivals
    PatrolCar.order(:call_sign).map do |car|
      count, total = arrivals.fetch(car.id, [ 0, 0 ])
      [ car, count, (minutes(total / count) if count.positive?) ]
    end
  end

  def false_alarms
    closed = @calls.where(status: :closed)
    FalseAlarms.new(count: closed.where(outcome: :false_alarm).count, closed: closed.count)
  end

  def false_alarm_sites
    counts = @calls.where(outcome: :false_alarm).joins(:guarded_site).group("guarded_sites.id")
                   .order(Arel.sql("count(*) DESC"), "guarded_sites.name", "guarded_sites.id").limit(top).count
    GuardedSite.find(counts.keys).zip(counts.values)
  end

  def top = TOPS.cover?(@top) ? @top : DEFAULT_TOP

  private

  def arrived = @calls.where("#{Call::FIRST_ARRIVAL} IS NOT NULL")

  def accepted = @calls.where.not(accepted_at: nil).where.not(dispatched_at: nil)

  def per(column) = [ arrived.group(column).count, arrived.group(column).average(MINUTES) ]

  # Per car, how many times it arrived and the minutes those arrivals took.
  def car_arrivals
    own = @calls.where.not(arrived_at: nil).group(:patrol_car_id)
    further = Backup.joins(:call).where(call_id: @calls.select(:id)).where.not(arrived_at: nil).group("backups.patrol_car_id")
    [ [ own.count, own.sum(OWN) ], [ further.count, further.sum(FURTHER) ] ].each_with_object({}) do |(counts, totals), all|
      counts.each { |car, count| all[car] = all.fetch(car, [ 0, 0 ]).zip([ count, totals[car] ]).map(&:sum) }
    end
  end

  # Every value given, in the order given, with zeros. The outcomes come in
  # the alphabet of their names, in the language in use.
  def counted(attribute, values)
    counts = @calls.group(attribute).count
    values.map { |value| [ value, counts.fetch(value, 0) ] }
  end

  def minutes(average) = average&.round(1)&.to_f

  def top_in_range
    errors.add(:base, :top_out_of_range, least: TOPS.min, most: TOPS.max) unless TOPS.cover?(@top)
  end
end
