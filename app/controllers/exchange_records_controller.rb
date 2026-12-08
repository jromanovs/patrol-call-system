# EVT-06: the record of the exchange with the external systems and the
# partners, for the administrator: newest first, by system or partner,
# period and answer, a page at a time.
class ExchangeRecordsController < ApplicationController
  PAGE = 50

  def index
    authorize ExchangeRecord
    @systems = ExternalSystem.order(:name)
    @partners = Partner.order(:name)
    @from = day(:from)
    @to = day(:to)
    page(ExchangeRecord.list(system: params[:system], partner: params[:partner], from: @from, to: @to, answer: params[:answer]))
  end

  private

  def page(records)
    @count = records.count
    @pages = [ @count.fdiv(PAGE).ceil, 1 ].max
    @page = params[:page].to_i.clamp(1, @pages)
    @records = records.offset((@page - 1) * PAGE).limit(PAGE)
  end

  # A day as the date field sends it; anything else is no day.
  def day(name)
    Date.iso8601(params[name].to_s)
  rescue Date::Error
    nil
  end
end
