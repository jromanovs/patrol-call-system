# DSP-05: the map is the main screen's; the old address leads there.
class MapsController < ApplicationController
  def show
    redirect_to root_path(site: params[:site].presence)
  end

  # #168: every site under an active contract, read once by the map of the
  # board, as its id, its place, its number and its name; answered again
  # only when a site or an address has changed.
  def places
    sites = GuardedSite.active.joins(:address)
    return unless stale?(etag: [ sites.count, sites.maximum(:updated_at), sites.maximum("addresses.updated_at") ])

    render json: sites.order(:id).pluck(:id, "addresses.longitude", "addresses.latitude", :contract_number, :name)
                      .map { |id, longitude, latitude, number, name| [ id, longitude.to_f, latitude.to_f, number, name ] }
  end
end
