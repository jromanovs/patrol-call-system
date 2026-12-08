# HND-15, BR-29: the dispatcher marks what became of a call-out for this
# installation; the partner is told.
class HandoverResultsController < CallStepsController
  def update
    handover = @call.handovers.find(params.expect(:handover_id))
    handover.mark!(params[:result])
    back_from_step(notice: t(".marked", partner: handover.partner.name))
  rescue ActiveRecord::RecordInvalid
    back_from_step(alert: t(".not_marked"))
  end
end
