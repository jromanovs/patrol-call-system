module Api
  module V1
    # EXP-03: the call-outs of partners by pages, in the order they were saved.
    class HandoversController < BaseController
      LIMIT = 100

      def index
        authorize Handover
        list = CallOutList.new(params.permit(:partner_id, :direction, :status, :result, :from, :to))
        page(list.handovers.includes(:partner, :call).order(:id), params.fetch(:limit, LIMIT).to_i.clamp(1, LIMIT))
      end

      private

      # One more than the page tells whether another page follows.
      def page(scope, limit)
        scope = scope.where("handovers.id > ?", params[:after].to_i) if params[:after].present?
        @handovers = scope.limit(limit + 1).to_a
        @next = (@handovers.pop && @handovers.last.id) if @handovers.size > limit
      end
    end
  end
end
