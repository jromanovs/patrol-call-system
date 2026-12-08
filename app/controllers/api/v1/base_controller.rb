module Api
  module V1
    # 4.2: JSON in and out. The user comes from the personal API key in the
    # Authorization header (BR-13, USR-04), never from a browser session, so
    # no form token is needed; the rights are those of the pages (BR-14). The
    # key may also be that of an external system (EXT-02).
    class BaseController < ActionController::API
      include ActionController::HttpAuthentication::Token::ControllerMethods
      include Pundit::Authorization

      # BR-33: the requests of each external system within the last minute, in
      # this process.
      COUNTS = ActiveSupport::Cache::MemoryStore.new

      # The fields of a record come at the top level of the JSON body.
      wrap_parameters false

      before_action :authenticate
      rate_limit to: 60, within: 1.minute, by: -> { Current.external_system.id }, store: COUNTS, scope: :external_systems,
                 with: -> { render json: { error: "More than 60 requests within a minute" }, status: :too_many_requests },
                 if: -> { Current.external_system }
      before_action :keep_system_to_its_calls
      before_action :keep_crew_to_its_steps
      # Every action decides on the rights, or says that it needs none.
      after_action :verify_authorized

      rescue_from(ActiveRecord::RecordNotFound) { render json: { error: "Not found" }, status: :not_found }
      rescue_from(Pundit::NotAuthorizedError) { forbid }
      rescue_from(ActionController::ParameterMissing) do |missing|
        render json: { error: "Missing field: #{missing.param}" }, status: :bad_request
      end
      rescue_from(ActionDispatch::Http::Parameters::ParseError) do
        render json: { error: "The request body is not valid JSON" }, status: :bad_request
      end

      # EVT-06: every request with the key of an external system is recorded
      # with its answer, also one refused or limited before the action.
      def process_action(...)
        super.tap { record_exchange if Current.external_system }
      end

      private

      def record_exchange
        kind = "#{request.method} #{request.route_uri_pattern.to_s.delete_suffix('(.:format)').gsub(/:(\w+)/, '{\\1}')}"
        Current.external_system.exchange_records.create!(direction: :received, kind:, status: response.status,
                                                         reference: exchange_reference, at: Time.current)
      end

      # What a request was about, told by the controller that answered it.
      def exchange_reference = nil

      def authenticate
        authenticate_with_http_token do |key, _options|
          Current.api_user = User.find_by_api_key(key)
          Current.external_system = ExternalSystem.find_by_api_key(key) unless Current.api_user
        end
        # EXT-01: the administrator sees when the system last sent a request.
        Current.external_system&.update_column(:last_used_at, Time.current)
        return if Current.api_user || Current.external_system

        headers["WWW-Authenticate"] = 'Bearer realm="patrol-call-system"'
        render json: { error: "Send the API key of an active user: Authorization: Bearer <key>" }, status: :unauthorized
      end

      def pundit_user = Current.user

      # EXT-05, BR-13: the key of an external system registers calls and reads
      # the calls it registered, nothing else (CallsController#show).
      def keep_system_to_its_calls
        return unless Current.external_system
        return if controller_name == "calls" && action_name.in?(%w[ create show ])
        return if controller_name == "events"

        forbid
      end

      # CRW-03: through the API the crew may only accept its own car's call
      # and record its arrival and closing (the policy checks the car).
      def keep_crew_to_its_steps
        return unless Current.user&.crew?
        return if controller_name == "call_steps" && action_name.in?(%w[ accept arrive close ])

        forbid
      end

      def forbid
        refusal = Current.external_system ? "Not allowed for an external system" : "Not allowed for your role"
        render json: { error: refusal }, status: :forbidden
      end

      # The fields and messages of the forms (FormsHelper#error_field): an
      # error of an association belongs to its id field. A filter has no
      # associations.
      def invalid(record)
        fields = record.errors.group_by do |error|
          record.class.try(:reflect_on_association, error.attribute)&.foreign_key || error.attribute.to_s
        end
        render json: { errors: fields.transform_values { |errors| errors.map(&:full_message) } },
               status: :unprocessable_content
      end

      # A refused deletion or step, with the reason (API-05, API-06).
      def refuse(reason) = render(json: { error: reason }, status: :unprocessable_content)
    end
  end
end
