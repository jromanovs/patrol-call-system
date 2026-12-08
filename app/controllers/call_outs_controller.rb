# EXP-01, EXP-02, EXP-04: the call-outs of partners, a view of the screen of
# calls: the list with its totals, the same as a file, and the comparison
# with a partner.
class CallOutsController < ApplicationController
  def index
    authorize Handover
    @list = CallOutList.new(params.permit(:partner_id, :direction, :status, :result, :from, :to))
    respond_to do |format|
      format.html { show_list }
      format.csv do
        send_data CallOutFile.new(@list.rows).text, type: "text/csv; charset=utf-8",
                                                    filename: "call-outs-#{@list.from}-#{@list.to}.csv"
      end
    end
  end

  private

  def show_list
    @partners = Partner.order(:name)
    @handovers = @list.rows
    @totals = @list.totals
    @comparison = PartnerComparison.new(@list.partner, @list) if params[:compare].present? && @list.partner
    @compared = @comparison&.run
  end
end
