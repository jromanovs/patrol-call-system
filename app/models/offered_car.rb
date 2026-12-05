# #166: the free car a call that waits is offered first: the nearest to its
# place in a straight line, the car of its district first at the same
# distance. With no free car placed, or a call without a place, the first
# free car of its district, without a distance.
OfferedCar = Data.define(:car, :position, :metres) do
  def self.for(call, positions)
    cars = PatrolCar.free_for(call).to_a
    return if cars.empty?

    nearest(call, cars, positions) || new(car: cars.first, position: nil, metres: nil)
  end

  # The order of the cars, the district first, decides between equal distances.
  def self.nearest(call, cars, positions)
    place = call.guarded_site&.address || call
    return if place.latitude.nil?

    placed = positions.index_by(&:patrol_car_id)
    cars.filter_map { |car| placed[car.id]&.then { |position| new(car:, position:, metres: position.metres_to(place)) } }
        .min_by.with_index { |offer, order| [ offer.metres, order ] }
  end
  private_class_method :nearest
end
