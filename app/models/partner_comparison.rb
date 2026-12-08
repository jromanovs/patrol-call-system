# EXP-04: the call-outs of a period compared with the partner's own list of
# them: what is absent on one side, and another status, time of arrival or
# result. Nothing is changed by it.
class PartnerComparison
  attr_reader :partner, :differences, :only_there

  def initialize(partner, list)
    @partner = partner
    @list = list
  end

  # The partner's list read, or nil when it did not answer.
  def run
    theirs = read or return
    ours = @list.handovers.where(partner:).index_by(&:number)
    @differences = ours.to_h { |number, handover| [ number, difference(handover, theirs.delete(number)) ] }.compact
    @differences.compact_blank!
    @only_there = theirs.values
    self
  end

  def agree? = differences.empty? && only_there.empty?

  def count = @list.handovers.where(partner:).count

  private

  def read
    url = "#{partner.base_url.delete_suffix('/')}/exchange/v1/handovers?#{{ from: @list.from, to: @list.to }.to_query}"
    headers = Webhook.headers(partner.outbound_secret, "list_#{SecureRandom.hex(8)}", Time.current, "", key: partner.outbound_key)
    status, body = Webhook.get(url, headers)
    JSON.parse(body)["handovers"].index_by { |each| each["number"] } if status == 200
  rescue JSON::ParserError, NoMethodError
    nil
  end

  def difference(handover, theirs)
    return I18n.t("call_outs.differences.absent") unless theirs

    [ (I18n.t("call_outs.differences.status", status: status_words(theirs["status"])) if theirs["status"] != handover.status),
      (I18n.t("call_outs.differences.arrival", time: arrival(theirs)) if minute(theirs["arrived_at"]) != minute(handover.arrived_at)),
      (I18n.t("call_outs.differences.result", result: result_words(theirs["result"])) if theirs["result"] != handover.final_result) ]
      .compact.join("; ")
  end

  def minute(time) = time && Time.zone.parse(time.to_s).change(sec: 0)

  def arrival(theirs) = theirs["arrived_at"] ? I18n.l(Time.zone.parse(theirs["arrived_at"]), format: "%H:%M") : "-"

  def status_words(status) = I18n.t("enums.handover.status.#{status}", default: status.to_s).downcase_first

  def result_words(result) = I18n.t("call_outs.results.#{result || 'in_progress'}").downcase_first
end
