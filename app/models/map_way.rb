# #168: a waiting call joined on the map to the free car nearest to it in a
# straight line; a call without a place, or with no free car, has none.
MapWay = Data.define(:position, :marker, :metres) do
  def self.for(markers, positions)
    markers.select { |marker| marker.call&.pending? }.filter_map do |marker|
      longitude, latitude = marker.position
      position, metres = CarPosition.nearest_free(positions, latitude, longitude)
      new(position:, marker:, metres:) if position
    end
  end

  # Longitude first, as the map takes it.
  def from = [ position.longitude.to_f, position.latitude.to_f ]

  def to = marker.position
end
