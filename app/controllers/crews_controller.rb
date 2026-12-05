# CRW-01: the crew screen — the car of the signed-in crew and its active call.
class CrewsController < ApplicationController
  skip_before_action :keep_crew_on_its_screen

  def show
    authorize :crew, :show?
    @car = Current.user.patrol_car
    # CRW-12: the call of a further car is the one it is sent to.
    @backup = @car.backups.active.first
    @call = served
    @dispatcher_closes = Setting.current.closed_by_dispatcher?
    @map = MapBuild.new.current
    @notice_key = CrewNotice.keys&.fetch(:public_key)
    # Its own call only, even when another car serves the same site; for a
    # crew's SOS, the place of the signal (BR-21).
    @marker = MapMarker.new(site: @call.guarded_site, call: @call) if @call&.destination && @map
    # CRW-11: the SOS this car raised, while it is active.
    @sos = SosCall.where(raised_by: @car, status: Call::ACTIVE).includes(:patrol_car, backups: :patrol_car).first
  end

  private

  # The call the crew serves; a call it has reported gives way to a new one (#178).
  def served
    (@backup ? Call.where(id: @backup.call_id) : @car.calls.where(status: Call::ACTIVE))
      .includes(:patrol_car, :step_positions, :raised_by, guarded_site: :address, backups: :patrol_car)
      .order(Call.arel_table[:reported_at].asc.nulls_first, :received_at).first
  end
end
