# The common part of the steps of a call (2.10): the call, the rights, and the
# answer on the board, or on the crew screen for the crew (CRW-02). A refused
# step returns there with its message.
class CallStepsController < ApplicationController
  before_action :set_call

  rescue_from CallStep::Refused do |refusal|
    back_from_step(alert: refusal.message)
  end

  private

  # #179: a step taken in the panel of the screen of calls comes back to it
  # with the same address; on the board and on the crew screen, as before.
  def back_from_step(**messages) = redirect_back_or_to(home_path, **messages)

  # The right a step asks for; the crew is granted only its own acceptance,
  # arrival and closing (CRW-03).
  def permission = :update?

  def set_call
    @call = authorize Call.find(params.expect(:call_id)), permission
  end

  def step = CallStep.new(@call, Current.user)

  # CRW-07: the crew's phone sends where it is, or nothing; the dispatcher's
  # steps keep no position.
  def crew_position
    params.slice(:latitude, :longitude, :accuracy).permit(:latitude, :longitude, :accuracy).to_h.symbolize_keys if Current.user.crew?
  end
end
