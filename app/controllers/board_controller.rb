# The main screen, the home page (DSP-03): the active calls beside the map of
# every site under an active contract, with the tracked cars (DSP-05, TRK-03).
class BoardController < ApplicationController
  def index
    @calls = Call.on_board.includes(:patrol_car, :step_positions, :raised_by, :acknowledged_by, guarded_site: :address,
                                    backups: :patrol_car).to_a
    @waiting, @in_progress = @calls.partition(&:pending?)
    # #199: the minutes after which a call that waits is marked.
    @setting = Setting.current
    @positions = CarPosition.of_tracked.to_a
    # #166: the car the first call that waits is offered.
    @offer = OfferedCar.for(@waiting.first, @positions) if @waiting.any?
    # #244, #316: the form of a new call asked for by the address comes with
    # the board, so that the column is drawn once.
    @call = AlarmCall.new if params[:register] && policy(AlarmCall.new).new?
    build = MapBuild.new
    @map = build.current
    return start_first_build(build) if @map.nil?

    mark_map
  end

  private

  # DSP-05, #168: the sites of the active calls and every crew's SOS; the
  # one asked for opens the map, with or without a call. The other sites are
  # drawn from zoom 15, from MapsController#places.
  def mark_map
    @sites = GuardedSite.active.count
    @markers = MapMarker.for(marked_sites)
    @sos = MapMarker.sos(@calls)
    # #278: the calls taken from a partner, at the places the partners gave.
    @partners = MapMarker.partner(@calls)
    mark_cars
    @focus = @markers.find { |marker| marker.site.id.to_s == params[:site] } ||
             @sos.find { |marker| marker.call.id.to_s == params[:sos] }
  end

  # TRK-03, #168: the tracked cars, turned where they went, and the way of
  # the car offered to each waiting call (#166).
  def mark_cars
    @headings = CarPosition.headings(@positions.map(&:patrol_car))
    @ways = MapWay.for(@markers + @sos + @partners, @positions)
  end

  def marked_sites
    asked = GuardedSite.includes(:address).find_by(id: params[:site]) if params[:site]
    (@calls.filter_map(&:guarded_site) + [ asked ]).compact.select(&:active?).uniq.sort_by { |site| [ site.name, site.id ] }
  end

  # STO-06: at most once an hour, so visits never repeat a failed download.
  def start_first_build(build)
    MapBuildJob.perform_later unless build.attempted_since?(1.hour.ago)
  end
end
