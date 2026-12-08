# PRT-07: the sites of ours on the list of a partner by site list. A site
# taken off the list is told first, then a site put on it.
class PartnerListsController < ApplicationController
  before_action :set_partner

  def edit
    @text = params[:q]
    @sites = GuardedSite.list(text: @text, sort: "number")
  end

  def update
    chosen = GuardedSite.where(id: Array(params[:site_ids]).compact_blank).to_a
    SiteShare.transaction do
      @partner.site_shares.where.not(guarded_site: chosen).destroy_all
      (chosen - @partner.listed_sites).each { |site| @partner.site_shares.create!(guarded_site: site) }
    end
    redirect_to partners_path(partner: @partner.id, part: "give"), notice: t(".saved", count: chosen.size), status: :see_other
  end

  private

  def set_partner
    @partner = authorize Partner.find(params.expect(:partner_id)), :update?
  end
end
