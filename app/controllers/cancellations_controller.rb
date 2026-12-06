# UPD-10: cancelling a pending, dispatched or accepted call with an optional reason.
class CancellationsController < CallStepsController
  def new; end

  def create
    step.cancel(params[:reason])
    back_from_step(notice: t(".cancelled"))
  end
end
