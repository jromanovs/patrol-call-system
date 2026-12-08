# Guarded sites (2.2): the list with search, filters and sorting, the site
# page, adding, editing and deleting.
class GuardedSitesController < ApplicationController
  # In the order of the form, where a refused form puts the focus (#182).
  FIELDS = %i[ number contract_number site_ref name client_name address_id site_type district contract_status keyholder_phone
               contract_start_date access_notes ].freeze

  # #174: so many sites are offered for what is typed, at most.
  OFFERED = 8

  before_action :set_site, only: %i[ show edit update destroy ]

  # #174: the sites under an active contract that match what is typed in the
  # form of a new call, each with its active call and the car it would be
  # offered.
  def search
    authorize AlarmCall.new, :new?
    @text = params[:q].to_s.strip
    @sites = @text.empty? ? [] : GuardedSite.active.starting(@text).includes(:address).limit(OFFERED).to_a
    @positions = CarPosition.of_tracked.to_a
    @busy = Call.on_board.where(guarded_site: @sites).includes(:patrol_car).index_by(&:guarded_site_id)
    render layout: false
  end

  # #182: the list, with the site of the address in the panel beside it.
  def index
    authorize GuardedSite
    screen(GuardedSite.find_by(id: params[:site]))
  end

  # The old address of a site opens the list with the site in the panel.
  def show = screen(@site)

  def new
    @site = authorize GuardedSite.new
    form
  end

  def edit = form

  def create
    @site = authorize GuardedSite.new(site_params)
    if @site.save
      redirect_to @site, notice: t(".created")
    else
      form(status: :unprocessable_content)
    end
  end

  # #182: also the contract suspended from the bar of the panel.
  def update
    if @site.update(site_params)
      redirect_to @site, notice: t(".updated")
    else
      form(status: :unprocessable_content)
    end
  end

  # DEL-01, DEL-02: a site with calls stays (BR-9).
  def destroy
    if @site.destroy
      redirect_to guarded_sites_path, notice: t(".deleted"), status: :see_other
    else
      redirect_to @site, status: :see_other, alert: @site.kept_reason
    end
  end

  private

  def screen(site)
    list
    @shown = site
    @asked = site&.deletable? && params[:ask] == "delete"
    @map = MapBuild.new.current if site
    @marker = MapMarker.for([ site ]).first if @map
    render :index
  end

  def form(status: :ok)
    list
    render :index, status:
  end

  def list
    @text = params[:q].to_s
    @sites = GuardedSite.list(text: @text, filters: params.permit(:site_type, :district, :contract_status),
                              sort: params[:sort], direction: params[:direction])
  end

  def default_sort = "name"
  helper_method :default_sort

  def set_site
    @site = authorize GuardedSite.find(params.expect(:id))
  end

  def site_params = params.expect(guarded_site: FIELDS)
end
