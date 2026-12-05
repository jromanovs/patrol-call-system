require "rails_helper"

# #166: the free car a call that waits for a car is offered first.
RSpec.describe OfferedCar do
  include_context "without the seeded records"

  let(:call) do
    create(:alarm_call, guarded_site: create(:guarded_site, district: :north,
                                                            address: create(:address, latitude: 56.9496, longitude: 24.1052)))
  end

  def car(call_sign, district: :centre, status: :available)
    create(:patrol_car, call_sign:, district:, status:, position_source: :traccar)
  end

  def at(car, longitude) = create(:car_position, patrol_car: car, latitude: 56.9496, longitude:)

  it "offers the free car nearest to the call in a straight line, with its place and distance in metres" do
    near = at(car("P-03"), 24.1482)
    positions = [ at(car("P-07"), 24.1852), near, at(car("P-12", status: :on_scene), 24.1052),
                  at(car("P-21", status: :out_of_service), 24.1060) ]

    expect(described_class.for(call, positions)).to eq(described_class.new(car: near.patrol_car, position: near, metres: 2608))
  end

  it "offers the car of the call's district first of two at the same distance" do
    positions = [ at(car("P-01"), 24.1482), at(car("P-09", district: :north), 24.0622) ]

    expect(described_class.for(call, positions).car.call_sign).to eq("P-09")
  end

  it "offers the first free car of the call's district, without a distance, when no free car has a position" do
    [ car("P-01"), car("P-05", district: :north), car("P-02", district: :north) ]
    positions = [ at(car("P-12", status: :on_scene), 24.1052) ]

    expect(described_class.for(call, positions)).to have_attributes(car: have_attributes(call_sign: "P-02"), position: nil, metres: nil)
  end

  it "offers none when no car is free" do
    expect(described_class.for(call, [ at(car("P-12", status: :on_scene), 24.1052) ])).to be_nil
  end

  # BR-21: the car that asks for help is not sent to itself.
  it "never offers a crew its own car for its SOS" do
    own = car("P-12")
    sos = create(:sos_call, raised_by: own, latitude: 56.9496, longitude: 24.1052)

    expect(described_class.for(sos, [ at(own, 24.1052), at(car("P-03"), 24.1482) ]).car.call_sign).to eq("P-03")
  end

  it "offers the first free car of the crew's district, without a distance, for an SOS without a place" do
    sos = create(:sos_call, raised_by: car("P-12", district: :east, status: :dispatched), latitude: nil, longitude: nil)
    [ car("P-01"), car("P-04", district: :east) ]

    expect(described_class.for(sos, [ at(car("P-03"), 24.1482) ])).to have_attributes(car: have_attributes(call_sign: "P-04"), metres: nil)
  end
end
