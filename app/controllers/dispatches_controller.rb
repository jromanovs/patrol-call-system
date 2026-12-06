# UPD-06, UPD-07, DYN-07: the dialog of free cars and the dispatch itself.
class DispatchesController < CallStepsController
  def new
    @cars = PatrolCar.free_for(@call)
  end

  def create
    car = PatrolCar.find(params.expect(:patrol_car_id))
    step.dispatch(car)
    back_from_step(notice: t(".dispatched", car: car.call_sign, place: @call.place))
  end
end
