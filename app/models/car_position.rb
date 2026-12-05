# TRK-03, BR-20: where a patrol car was, as its position source sent it — the
# Traccar Client app or the crew screen of its crew's phone; kept for the
# period the administrator sets (TRK-05).
class CarPosition < ApplicationRecord
  # A car is shown, and its place taken for an SOS, at a position this fresh.
  SHOWN = 30.days
  # A phone's clock may run ahead; beyond this its time is not believed.
  AHEAD = 5.minutes
  # #168: a car that moved less than this, in metres, between its last two
  # positions stood; a receiver puts a standing car a few metres off each time.
  MOVED = 10

  belongs_to :patrol_car

  enum :source, PatrolCar.position_sources.except("not_tracked"), validate: true

  validates :latitude, presence: true, numericality: { in: -90..90 }
  validates :longitude, presence: true, numericality: { in: -180..180 }
  validates :accuracy, numericality: { greater_than_or_equal_to: 0, only_integer: true }, allow_nil: true
  validates :recorded_at, presence: true

  # The newest position taken by each car, by default within the 30 days,
  # each found through the car's own index rather than by reading all
  # positions; with no age asked for, of any age that is kept.
  def self.latest(since: SHOWN.ago)
    newest = sanitize_sql_array([ <<~SQL.squish, since || Time.zone.at(0) ])
      SELECT newest.id FROM patrol_cars, LATERAL (SELECT id FROM car_positions
      WHERE car_positions.patrol_car_id = patrol_cars.id AND car_positions.recorded_at >= ?
      ORDER BY car_positions.recorded_at DESC LIMIT 1) newest
    SQL
    where("car_positions.id IN (#{newest})")
  end

  # #168: where each car went between its last two positions, in whole
  # degrees clockwise from the north; 0, up on the map, for a car that stood.
  # The two are found through the car's own index, as the newest one is.
  def self.headings(cars)
    lasts = sanitize_sql_array([ <<~SQL.squish, cars.map(&:id) ])
      SELECT last.id FROM patrol_cars, LATERAL (SELECT id FROM car_positions
      WHERE car_positions.patrol_car_id = patrol_cars.id ORDER BY car_positions.recorded_at DESC LIMIT 2) last
      WHERE patrol_cars.id IN (?)
    SQL
    ways = where("car_positions.id IN (#{lasts})").order(:recorded_at).group_by(&:patrol_car_id)
    cars.to_h { |car| [ car.id, heading(*ways.fetch(car.id, [])) ] }
  end

  def self.heading(from = nil, to = nil)
    return 0 if to.nil? || StepPosition.distance(from.latitude, from.longitude, to.latitude, to.longitude) < MOVED

    bearing(from, to)
  end

  # The initial bearing of the great circle from one place to another.
  def self.bearing(from, to)
    start, rise = [ from, to ].map { |place| StepPosition.radians(place.latitude) }
    run = StepPosition.radians(to.longitude - from.longitude)
    across = Math.cos(rise)
    north = (Math.cos(start) * Math.sin(rise)) - (Math.sin(start) * across * Math.cos(run))
    (Math.atan2(Math.sin(run) * across, north) * 180 / Math::PI).round % 360
  end
  private_class_method :heading, :bearing

  # #168: the free car nearest to a place in a straight line, with its
  # distance in metres; none when no car is free.
  def self.nearest_free(positions, latitude, longitude)
    positions.select { |position| position.patrol_car.available? }
             .map { |position| [ position, StepPosition.distance(position.latitude, position.longitude, latitude, longitude) ] }
             .min_by(&:last)
  end

  # #166: how far a place is from this position in a straight line, in metres.
  def metres_to(place) = StepPosition.distance(latitude, longitude, place.latitude, place.longitude)

  # TRK-03, BR-20: the newest position of each tracked car.
  def self.of_tracked
    latest.includes(:patrol_car).merge(PatrolCar.where.not(position_source: :not_tracked)).references(:patrol_cars)
          .order("patrol_cars.call_sign")
  end

  # TRK-05: run once a night by CarPositionPruneJob. The period counts from
  # the day a position came: a phone's clock set to the past ends no record
  # early.
  def self.prune = where(created_at: ...Setting.current.kept.ago).delete_all

  # TRK-05: the day the oldest kept position came.
  def self.kept_since = minimum(:created_at)&.to_date

  # API-11: the app's fields — lat, lon, accuracy in metres and timestamp in
  # seconds; without a believable timestamp, the time it arrived.
  def self.reported(fields)
    place(fields[:lat], fields[:lon], fields[:accuracy]).merge(recorded_at: taken_at(fields[:timestamp]))
  end

  # TRK-04: what the crew screen sends, taken at the time it came.
  def self.from_phone(fields)
    place(fields[:latitude], fields[:longitude], fields[:accuracy]).merge(recorded_at: Time.current)
  end

  def self.place(latitude, longitude, accuracy)
    accuracy = Float(accuracy, exception: false)
    accuracy = nil unless accuracy&.between?(0, StepPosition::EARTH)
    { latitude: Float(latitude, exception: false), longitude: Float(longitude, exception: false),
      accuracy: accuracy&.round }
  end

  def self.taken_at(timestamp)
    seconds = Integer(timestamp, exception: false)
    now = Time.current
    seconds&.between?(0, (now + AHEAD).to_i) ? Time.zone.at(seconds) : now
  end
end
