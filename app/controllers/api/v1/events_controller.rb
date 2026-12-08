module Api
  module V1
    # EVT-05: the events of the external system of the key, after the number
    # of the last one it has, in order.
    class EventsController < BaseController
      LIMIT = 100

      def index
        raise Pundit::NotAuthorizedError unless Current.external_system

        skip_authorization
        @after = params[:after].presence || "0"
        unless @after.is_a?(String) && @after.match?(/\A\d+\z/)
          return render(json: { errors: { after: [ "must be a whole number of 0 or more" ] } }, status: :unprocessable_content)
        end

        events = Current.external_system.outbound_events.where(id: (@after.to_i + 1)..).order(:id).limit(LIMIT).to_a
        render json: { events: events.map(&:payload), after: events.last&.id || @after.to_i }
      end

      private

      def exchange_reference = "after #{@after}"
    end
  end
end
