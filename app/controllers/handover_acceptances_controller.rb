# HND-05: the contractor's dispatcher takes a call a partner handed over.
class HandoverAcceptancesController < CallStepsController
  def create
    handover = @call.handovers.received.offered.first!
    handover.accept!
    back_from_step(notice: t(".accepted", partner: handover.partner.name))
  end
end
