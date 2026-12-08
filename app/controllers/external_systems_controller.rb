# EXT-01, EXT-06: the external systems for the administrator. The list, with a
# system, its form or its new key in the panel beside it, and the setting of
# the car a call of a system sends by itself.
class ExternalSystemsController < ApplicationController
  before_action :set_system, only: %i[ edit update destroy key ]

  # A key just issued is shown on this one page; no cache keeps it, the
  # browser's included.
  def index
    authorize ExternalSystem
    @issued = flash[:external_key]
    no_store if @issued
    @shown = ExternalSystem.find_by(id: @issued ? @issued["system"] : params[:system])
    @asked = @shown && params[:ask] == "delete" && @shown.calls.none?
    list
  end

  def new
    @system = authorize ExternalSystem.new
    form
  end

  # EXT-01: a new system gets its key at once.
  def create
    @system = authorize ExternalSystem.new(system_params)
    @system.save ? issue : form(status: :unprocessable_content)
  end

  def edit = form

  # Also the system made inactive or active again from the bar of the panel.
  def update
    if @system.update(system_params)
      redirect_to external_systems_path(system: @system.id), notice: t(".updated"), status: :see_other
    else
      form(status: :unprocessable_content)
    end
  end

  # BR-9: a system with calls stays.
  def destroy
    if @system.destroy
      redirect_to external_systems_path, notice: t(".deleted"), status: :see_other
    else
      redirect_to external_systems_path(system: @system.id), alert: @system.kept_reason, status: :see_other
    end
  end

  # EXT-01: a new key replaces the old one at once.
  def key = issue

  private

  # The key travels to the page in the flash of the encrypted session, for
  # one request only, so that a reload of the page issues nothing and shows
  # no key (as TrackingsController#issue_key).
  def issue
    replaced = @system.api_key_digest.present?
    key = @system.issue_api_key
    flash[:external_key] = { "system" => @system.id, "key" => key, "secret" => @system.signing_secret, "replaced" => replaced }
    redirect_to external_systems_path(system: @system.id), status: :see_other
  end

  def list
    @text = params[:q]
    @systems = ExternalSystem.list(text: @text, state: params[:state]).to_a
    @in_week = Call.where(external_system_id: @systems, received_at: 7.days.ago..).group(:external_system_id).count
    @setting = Setting.current
  end

  def form(status: :ok)
    list
    render :index, status:
  end

  def set_system
    @system = authorize ExternalSystem.find(params.expect(:id))
  end

  def system_params = params.expect(external_system: %i[ name events_url active ])
end
