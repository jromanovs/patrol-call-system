# HND-05: the contractor's dispatcher refuses a call a partner handed over,
# with a reason, which cancels it.
class HandoverRefusalsController < CallStepsController
  def new; end

  def create
    handover = @call.handovers.received.offered.first!
    handover.refuse!(params[:reason])
    back_from_step(notice: t(".refused", partner: handover.partner.name))
  rescue Handover::Refused => refusal
    back_from_step(alert: refusal.message)
  end
end
