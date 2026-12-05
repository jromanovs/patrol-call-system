require "rails_helper"

# #168, #166: the way on the map from a call that waits to the car the board
# offers it.
RSpec.describe MapWay do
  include_context "without the seeded records"

  def at(car, longitude) = create(:car_position, patrol_car: car, latitude: 56.9496, longitude:)

  # BR-21: the car that asks for help is not sent to itself.
  it "never joins a crew's SOS to its own car" do
    own = create(:patrol_car, call_sign: "P-12", position_source: :traccar)
    sos = create(:sos_call, raised_by: own, latitude: 56.9496, longitude: 24.1052)
    other = at(create(:patrol_car, call_sign: "P-03", position_source: :traccar), 24.1482)

    expect(described_class.for(MapMarker.sos([ sos ]), [ at(own, 24.1052), other ]).map(&:position)).to eq([ other ])
  end
end
