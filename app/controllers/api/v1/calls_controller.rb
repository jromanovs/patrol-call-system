module Api
  module V1
    # API-01, API-02: the calls, with the filters and order of the call list
    # (FLT-01 … FLT-03, SRT-01).
    class CallsController < BaseController
      # The kind of each call as the API names it.
      KINDS = { AlarmCall => "alarm", ClientCall => "client", SosCall => "sos" }.freeze
      PEOPLE = %i[ registered_by dispatched_by raised_by acknowledged_by ].freeze

      def index
        authorize Call
        filter = CallFilter.new(params.permit(*::CallsController::FILTERS))
        return invalid(filter) if filter.invalid?

        @calls = filter.results.includes(*PEOPLE, :external_system, backups: :patrol_car, handovers: :partner)
      end

      def show
        call = Call.includes(:guarded_site, :patrol_car, :external_system, *PEOPLE, backups: :patrol_car, handovers: :partner)
                   .find(params.expect(:id))
        @call = Current.external_system ? own(call) : authorize(call)
      end

      # API-03: an alarm or a client call, registered by the user of the key
      # (ADD-05, ADD-07); the boards refresh as after the form (API-08).
      def create
        return register_from_system if Current.external_system

        kind = ::CallsController::KINDS.fetch(params[:kind], AlarmCall)
        @call = authorize kind.new(fields(kind).merge(params.permit(:guarded_site_id, :received_at))
                                               .merge(registered_by: Current.user))
        @call.save ? render(:show, status: :created) : invalid(@call)
      end

      # API-04: an active call only (BR-7).
      def update
        @call = authorize Call.find(params.expect(:id))
        @call.update(fields(@call.class)) ? render(:show) : invalid(@call)
      end

      # API-05: a finished call, by the supervisor or the administrator (BR-8, BR-14).
      def destroy
        call = authorize Call.find(params.expect(:id))
        call.destroy ? head(:no_content) : refuse(call.errors.full_messages.to_sentence)
      end

      private

      # The fields of the call form for an alarm or a client call.
      def fields(kind) = params.permit(*::CallsController::COMMON, *::CallsController::OWN.fetch(kind))

      # EXT-05: an external system reads only the calls it registered.
      def own(call)
        skip_authorization
        raise Pundit::NotAuthorizedError unless call.external_system_id == Current.external_system.id

        call
      end

      # EXT-02 ... EXT-04, BR-25: the call of an alarm, registered once; the
      # same alarm again gives that call, changed in nothing. The site is the
      # one the software knows by its number.
      def register_from_system
        skip_authorization
        @call = earlier
        return render(:show) if @call

        kind = ::CallsController::KINDS.fetch(params[:kind], AlarmCall)
        @call = kind.new(fields(kind).merge(params.permit(:received_at, :external_id, :site_ref))
                                     .merge(origin: :system, external_system: Current.external_system,
                                            guarded_site: GuardedSite.find_by_ref(params[:site_ref])))
        return invalid(@call) unless @call.save

        dispatch_nearest if Setting.current.auto_dispatch?
        render :show, status: :created
      rescue ActiveRecord::RecordNotUnique
        # The same alarm sent twice at the same moment: the second gives the
        # call of the first.
        @call = earlier
        render :show
      end

      # EVT-06: the call and the alarm a request of an external system was about.
      def exchange_reference
        return "call #{@call.id}" if action_name == "show" && @call
        return unless action_name == "create"

        [ ("call #{@call.id}" if @call&.persisted?), ("alarm #{params[:external_id]}" if params[:external_id].present?) ]
          .compact.join(", ").presence
      end

      def earlier
        number = params.permit(:external_id)[:external_id]
        Current.external_system.calls.find_by(external_id: number.to_s) if number.present?
      end

      # EXT-06: the car the board would offer, sent at once. With no free car,
      # or with that car sent by a dispatcher in the meantime, the call waits.
      def dispatch_nearest
        offer = OfferedCar.for(@call, CarPosition.of_tracked.to_a)
        CallStep.new(@call, nil).dispatch(offer.car) if offer
      rescue CallStep::Refused
        @call.reload
      end
    end
  end
end
