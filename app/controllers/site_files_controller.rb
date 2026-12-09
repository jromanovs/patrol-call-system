# FIL-01, FIL-02: the pictures of a site, added and deleted by the staff in
# the panel of the site, and sent only to the staff and to the crew of a car
# with an active call for the site (BR-13).
class SiteFilesController < ApplicationController
  skip_before_action :keep_crew_on_its_screen, only: :show
  before_action :set_site

  def show
    authorize @site, :see_pictures?
    picture = @site.site_files.find(params.expect(:id))
    expires_in 1.day, private: true
    send_data picture.file.download, type: picture.file.content_type, disposition: "inline",
                                     filename: "site-#{@site.id}-picture-#{picture.id}#{picture.extension}"
  rescue ActiveStorage::FileNotFoundError
    head :not_found
  end

  # A refused picture is told on the site, as a refused photo of a call is.
  def create
    authorize @site, :update?
    picture = @site.site_files.new(params.fetch(:site_file, {}).permit(:file, :caption))
    if picture.save
      redirect_to guarded_site_path(@site), notice: t(".added"), status: :see_other
    else
      redirect_to guarded_site_path(@site), alert: picture.errors.full_messages.first, status: :see_other
    end
  end

  def destroy
    authorize @site, :update?
    @site.site_files.find(params.expect(:id)).destroy!
    redirect_to guarded_site_path(@site), notice: t(".deleted"), status: :see_other
  end

  private

  # #285: a site of ours, or a site a partner gave, whose pictures are only shown.
  def set_site
    @site = params[:partner_site_id] ? PartnerSite.find(params.expect(:partner_site_id)) : GuardedSite.find(params.expect(:guarded_site_id))
  end
end
