# Patrol cars (2.3): the list with search, filters and sorting, the car page,
# adding, editing, putting out of service and deleting.
class PatrolCarsController < ApplicationController
  FIELDS = %i[ call_sign plate_number model crew_size district status ].freeze

  before_action :set_car, only: %i[ show edit update destroy ]

  # #182: the list, with the car of the address in the panel beside it.
  def index
    authorize PatrolCar
    screen(PatrolCar.find_by(id: params[:car]))
  end

  # The old address of a car opens the list with the car in the panel.
  def show = screen(@car)

  def new
    @car = authorize PatrolCar.new
    form
  end

  def edit = form

  def create
    @car = authorize PatrolCar.new(car_params)
    if @car.save
      redirect_to @car, notice: t(".created")
    else
      form(status: :unprocessable_content)
    end
  end

  # #182: also the car put out of service from the bar of the panel.
  def update
    if @car.update(car_params)
      redirect_to @car, notice: t(".updated")
    else
      form(status: :unprocessable_content)
    end
  end

  # DEL-03, DEL-04: a car with calls, crew users or kept positions stays (BR-9, BR-20).
  def destroy
    if @car.destroy
      redirect_to patrol_cars_path, notice: t(".deleted"), status: :see_other
    else
      redirect_to @car, status: :see_other, alert: @car.kept_reason
    end
  end

  private

  def screen(car)
    list
    @shown = car
    @asked = car&.deletable? && params[:ask] == "delete"
    render :index
  end

  def form(status: :ok)
    list
    render :index, status:
  end

  def list
    @text = params[:q].to_s
    @cars = PatrolCar.list(text: @text, filters: params.permit(:status, :district),
                           sort: params[:sort], direction: params[:direction])
  end

  def default_sort = "call_sign"
  helper_method :default_sort

  def set_car
    @car = authorize PatrolCar.find(params.expect(:id))
  end

  def car_params = PatrolCar.by_hand(params.expect(patrol_car: FIELDS), @car)
end
