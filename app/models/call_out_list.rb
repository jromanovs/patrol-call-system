# EXP-01 ... EXP-03: the handovers of a period as the accountant reads them,
# by partner, direction, status and result; the result is the one marked, or
# else the one the status suggests (BR-29). A handover still live has none.
class CallOutList
  RESULT = "COALESCE(handovers.result, CASE handovers.status WHEN 6 THEN 0 WHEN 4 THEN 1 WHEN 2 THEN 2 WHEN 3 THEN 2 " \
           "WHEN 7 THEN 2 END)".freeze
  DAYS = 30
  RESULTS = [ *Handover::RESULTS.keys.map(&:to_s), "in_progress" ].freeze

  attr_reader :from, :to, :partner_id, :direction, :status, :result

  def initialize(params = {})
    @partner_id = params[:partner_id].presence&.to_i
    @direction = params[:direction].presence_in(Handover.directions.keys)
    @status = params[:status].presence_in(Handover.statuses.keys)
    @result = params[:result].presence_in(RESULTS)
    @to = day(params[:to]) || Date.current
    @from = day(params[:from]) || (@to - (DAYS - 1))
  end

  def partner = (Partner.find_by(id: partner_id) if partner_id)

  def handovers
    scope = Handover.where(offered_at: from.beginning_of_day..to.end_of_day)
    { partner_id:, direction:, status: }.compact.each { |name, value| scope = scope.where(name => value) }
    return scope unless result
    return scope.where("#{RESULT} IS NULL") if result == "in_progress"

    scope.where("#{RESULT} = ?", Handover::RESULTS.fetch(result.to_sym))
  end

  # The newest first, with what each row shows.
  def rows = handovers.includes(:partner, call: [ :partner_site, { guarded_site: :address } ]).order(offered_at: :desc, id: :desc)

  # The number of handovers of each result, "in_progress" for those without.
  def totals
    handovers.group(Arel.sql(RESULT)).count.to_h { |value, count| [ value ? Handover::RESULTS.key(value).to_s : "in_progress", count ] }
  end

  # EXP-04: the handovers with one partner, as the other installation
  # compares them with its own.
  def listing(partner)
    handovers.where(partner:).map do |handover|
      { "number" => handover.number, "status" => handover.status, "arrived_at" => handover.arrived_at&.iso8601,
        "result" => handover.final_result }
    end
  end

  def query = { partner_id:, direction:, status:, result:, from: from.iso8601, to: to.iso8601 }.compact

  private

  def day(value)
    Date.iso8601(value.to_s)
  rescue Date::Error
    nil
  end
end
