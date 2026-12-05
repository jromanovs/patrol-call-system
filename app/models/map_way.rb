# #168, #166: a waiting call joined on the map to the free car the board
# offers it, when that car has a position; a call without a place, or with
# no free car, has none.
MapWay = Data.define(:position, :marker, :metres) do
  def self.for(markers, positions)
    markers.select { |marker| marker.call&.pending? }.filter_map do |marker|
      offer = OfferedCar.for(marker.call, positions)
      new(position: offer.position, marker:, metres: offer.metres) if offer&.position
    end
  end

  # Longitude first, as the map takes it.
  def from = [ position.longitude.to_f, position.latitude.to_f ]

  def to = marker.position
end
