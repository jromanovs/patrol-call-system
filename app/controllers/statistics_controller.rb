# #179: the statistics are the view Summary of the screen of calls; their old
# address leads there with its filter and its N of sites (CALC-04).
class StatisticsController < ApplicationController
  FILTERS = CallsController::FILTERS - %i[ sort direction ]

  def show
    authorize :statistics
    redirect_to calls_path(view: "summary", **params.permit(*FILTERS, :top).to_h.compact_blank.symbolize_keys)
  end
end
