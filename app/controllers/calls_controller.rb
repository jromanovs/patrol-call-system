# Registering alarm and client calls (ADD-05, ADD-07) and editing an active
# call (UPD-05); the active calls are shown on the board.
class CallsController < ApplicationController
  KINDS = { "alarm" => AlarmCall, "client" => ClientCall }.freeze
  COMMON = %i[ priority description ].freeze
  # A crew's SOS has no fields of its own to edit (BR-21).
  OWN = { AlarmCall => %i[ alarm_type sensor_zone ], ClientCall => %i[ caller_name caller_phone ], SosCall => [] }.freeze

  FILTERS = %i[ q status priority kind district site_id car_id from to sort direction ].freeze

  before_action :set_sites, only: %i[ new create ]
  before_action :set_call, only: %i[ show edit update destroy ]

  # FLT-01 … FLT-03, SRT-01, DYN-06
  def index
    authorize Call
    @filter = CallFilter.new(params.permit(*FILTERS))
    @filter.validate
    @calls = @filter.results
  end

  # DSP-02
  def show; end

  def new
    @call = authorize AlarmCall.new
    # #174: Register call on the board opens the form in the column.
    render :register if turbo_frame_request_id == "register"
  end

  def create
    kind = KINDS.fetch(params.dig(:call, :kind), AlarmCall)
    fields = params.expect(call: [ :kind, :guarded_site_id, :received_at, *COMMON, *OWN.fetch(kind) ]).except(:kind)
    @call = authorize kind.new(fields.merge(registered_by: Current.user))
    zone = drop_zone if params[:column]
    if @call.save
      registered(zone)
    else
      render params[:column] ? :register : :new, status: :unprocessable_content
    end
  end

  def edit; end

  def update
    if @call.update(params.expect(call: [ *COMMON, *OWN.fetch(@call.class) ]))
      redirect_to root_path, notice: t(".updated")
    else
      render :edit, status: :unprocessable_content
    end
  end

  # DEL-05, DEL-06
  def destroy
    if @call.destroy
      redirect_to calls_path, notice: t(".deleted"), status: :see_other
    else
      redirect_to call_path(@call), alert: @call.errors.full_messages.to_sentence, status: :see_other
    end
  end

  private

  # #174: a zone that is not accepted does not stop a registration in the
  # column; the call is saved without it, and the message names it.
  def drop_zone
    return unless @call.is_a?(AlarmCall) && @call.sensor_zone_before_type_cast.present?
    return if @call.tap(&:validate).errors.exclude?(:sensor_zone)

    @call.sensor_zone_before_type_cast.tap { @call.sensor_zone = nil }
  end

  # ADD-05, ADD-07; #174: from the column the car offered is sent with the
  # call, or the dialog of the cars opens on the board. A car taken meanwhile
  # leaves the call waiting, refused as the dialog refuses it.
  def registered(zone)
    notice = t(".registered.#{@call.model_name.i18n_key}")
    notice = t(".without_zone", call: notice, zone:, least: AlarmCall::ZONES.min, most: AlarmCall::ZONES.max) if zone
    car = PatrolCar.find_by(id: params[:dispatch_car_id]) if params[:dispatch_car_id].present?
    CallStep.new(@call, Current.user).dispatch(car) if car
    notice = t(".dispatched", call: notice, car: car.call_sign, place: @call.place) if car
    back_to_board(notice:)
  rescue CallStep::Refused => refusal
    back_to_board(notice:, alert: refusal.message)
  end

  # The form in the column opens the board anew by a visit of the browser, so
  # that the board, its map and the message are drawn whole.
  def back_to_board(**messages)
    place = params[:then] == "choose" ? root_path(dispatch: @call.id) : root_path
    return redirect_to(place, flash: messages) unless params[:column] && request.format.turbo_stream?

    messages.each { |kind, words| flash[kind] = words }
    render turbo_stream: helpers.tag.turbo_stream(action: "visit", location: place)
  end

  def default_sort = "received_at"
  helper_method :default_sort

  def default_direction = "desc"

  # BR-1: only a site with an active contract can receive a call.
  def set_sites
    @sites = GuardedSite.active.order(:name)
  end

  def set_call
    @call = authorize Call.find(params.expect(:id))
  end
end
