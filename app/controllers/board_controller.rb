# The main screen, the home page (DSP-03): the active calls beside the map of
# every site under an active contract, with the tracked cars (DSP-05, TRK-03).
class BoardController < ApplicationController
  def index
    @calls = Call.on_board.includes(:patrol_car, :step_positions, :raised_by, :acknowledged_by, guarded_site: :address,
                                    backups: :patrol_car).to_a
    @waiting, @in_progress = @calls.partition(&:pending?)
    build = MapBuild.new
    @map = build.current
    return start_first_build(build) if @map.nil?

    mark_map
  end

  private

  # DSP-05: every site under an active contract and every crew's SOS; the
  # one asked for opens the map.
  def mark_map
    @positions = CarPosition.of_tracked
    @markers = MapMarker.for(GuardedSite.active.includes(:address).order(:name, :id))
    @sos = MapMarker.sos(@calls)
    @focus = @markers.find { |marker| marker.site.id.to_s == params[:site] } ||
             @sos.find { |marker| marker.call.id.to_s == params[:sos] }
  end

  # STO-06: at most once an hour, so visits never repeat a failed download.
  def start_first_build(build)
    MapBuildJob.perform_later unless build.attempted_since?(1.hour.ago)
  end
end
