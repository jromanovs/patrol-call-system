# HND-07, HND-08, BR-28: the dispatcher withdraws a handover, with a reason,
# before the contractor's crew is on site.
class HandoverWithdrawalsController < CallStepsController
  before_action :set_handover

  def new; end

  def create
    @handover.withdraw!(params[:reason])
    back_from_step(notice: t(".withdrawn", partner: @handover.partner.name))
  rescue Handover::Refused => refusal
    back_from_step(alert: refusal.message)
  end

  private

  def set_handover
    @handover = @call.handovers.sent.find(params.expect(:handover_id))
  end
end
