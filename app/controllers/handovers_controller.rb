# HND-01, HND-02, HND-14: the dispatcher hands a call over to a partner that
# may take its site, from the board or the panel of the call.
class HandoversController < CallStepsController
  def new
    @offered = Partner.offered_for(@call)
  end

  def create
    partner = Partner.offered_for(@call).map(&:first).find { |each| each.id.to_s == params[:partner_id].to_s }
    return back_from_step(alert: t(".not_offered")) unless partner

    Handover.offer(@call, partner, by: Current.user)
    back_from_step(notice: t(".handed", partner: partner.name))
  end
end
