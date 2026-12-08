# HND-06, BR-27: what the contractor's installation returns with each step of
# its call, by the rules it keeps for the principal; the steps themselves and
# the outcome always.
class CallOut
  def initialize(handover, call)
    @handover = handover
    @call = call
  end

  def dispatched
    car = @call.patrol_car
    returned("call_sign" => [ "call_sign", car&.call_sign ], "crew_names" => [ "crew_names", car&.crew&.map(&:name)&.join(", ") ])
  end

  def arrived = returned("arrival_position" => [ "step_positions", position(:arrival) ])

  def completed
    { "outcome" => @call.outcome }.compact.merge(
      returned("note" => [ "crew_note", @call.reported_note.presence || @call.closing_note ],
               "closing_position" => [ "step_positions", position(:closing) ], "track" => [ "track", track ])
    )
  end

  private

  def returned(fields)
    fields.filter_map { |name, (rule, value)| [ name, value ] if value.present? && @handover.returns?(rule) }.to_h
  end

  def position(step)
    found = @call.step_positions.find { |each| each.step == step.to_s && each.backup_id.nil? && each.known? }
    { "latitude" => found.latitude.to_f, "longitude" => found.longitude.to_f, "accuracy" => found.accuracy }.compact if found
  end

  # The positions of the car from its dispatch on: never one outside the call.
  def track
    car = @call.patrol_car
    return unless car && @call.dispatched_at

    car.car_positions.where(recorded_at: @call.dispatched_at..).order(:recorded_at).map do |each|
      { "latitude" => each.latitude.to_f, "longitude" => each.longitude.to_f, "accuracy" => each.accuracy, "at" => each.recorded_at.iso8601 }
    end.presence
  end
end
