# HND-16: when the two installations disagree about a handover, each takes
# the status of the side that sets it: the contractor's for acceptance,
# refusal, the steps and completion; the principal's for withdrawal and
# recall. The other side's status is taken as it is, past the order its
# statuses here would allow.
class HandoverSync
  CONTRACTOR = %w[ accepted rejected on_scene completed ].freeze
  PRINCIPAL = %w[ withdrawn recalled ].freeze
  TIMES = %w[ accepted_at dispatched_at crew_accepted_at arrived_at completed_at ended_at ].freeze

  def initialize(handover)
    @handover = handover
  end

  def run
    theirs = read or return
    status = theirs["status"]
    if @handover.sent? && CONTRACTOR.include?(status)
      take(status, theirs)
      @handover.call.follow_handovers
    elsif @handover.received? && PRINCIPAL.include?(status)
      take(status, theirs)
      CallStep.new(@handover.call, nil).cancel(theirs["reason"]) if @handover.call.status.in?(Call::ACTIVE)
    end
  end

  private

  def read
    partner = @handover.partner
    url = "#{partner.base_url.delete_suffix('/')}/exchange/v1/handovers/#{@handover.number}"
    headers = Webhook.headers(partner.outbound_secret, "read_#{SecureRandom.hex(8)}", Time.current, "", key: partner.outbound_key)
    status, body = Webhook.get(url, headers)
    JSON.parse(body) if status == 200
  rescue JSON::ParserError
    nil
  end

  def take(status, theirs)
    changes = theirs.slice(*TIMES).compact.merge("status" => Handover.statuses.fetch(status), "updated_at" => Time.current)
    @handover.update_columns(changes)
  end
end
