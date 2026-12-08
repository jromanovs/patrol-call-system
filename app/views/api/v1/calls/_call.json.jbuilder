json.id call.id
json.kind Api::V1::CallsController::KINDS.fetch(call.class)
json.origin call.origin
# EXT-07: the external system that registered the call, and its number of the alarm.
json.external_system call.external_system&.name
json.external_id call.external_id
json.call(call, :priority, :status, :outcome, :alarm_type, :sensor_zone, :caller_name, :caller_phone, :description,
          :closing_note, :cancellation_reason)
if call.guarded_site
  json.site { json.call(call.guarded_site, :id, :number, :name, :contract_number) }
else
  json.site nil
end
if call.patrol_car
  json.car { json.call(call.patrol_car, :id, :call_sign) }
else
  json.car nil
end
%i[ received_at dispatched_at accepted_at arrived_at closed_at ].each { |step| json.set! step, call.public_send(step)&.iso8601 }
json.response_minutes call.response_minutes
json.handling_minutes call.handling_minutes
json.registered_by call.registered_by&.name
json.dispatched_by call.dispatched_by&.name
# BR-21: what only a crew's SOS has; null for a call at a site.
if call.raised_by
  json.raised_by { json.call(call.raised_by, :id, :call_sign) }
else
  json.raised_by nil
end
if call.raised_by && call.placed?
  json.place do
    json.merge!(latitude: call.latitude.to_f, longitude: call.longitude.to_f, accuracy: call.accuracy,
                placed_at: call.placed_at&.iso8601)
  end
else
  json.place nil
end
json.signals call.signals
json.signalled_at call.signalled_at&.iso8601
json.acknowledged_at call.acknowledged_at&.iso8601
json.acknowledged_by call.acknowledged_by&.name
# HND-01, BR-29: the handovers of the call, each with the times of its steps
# and the result of each side.
json.handovers call.handovers.sort_by(&:offered_at) do |handover|
  json.call(handover, :number)
  json.partner handover.partner.name
  json.call(handover, :direction, :status)
  %i[ offered_at accepted_at dispatched_at crew_accepted_at arrived_at completed_at ended_at ].each do |step|
    json.set! step, handover.public_send(step)&.iso8601
  end
  json.call(handover, :result, :partner_result)
end
# BR-22: the further cars sent to the call, each with the times of its steps.
json.backups call.backups.sort_by(&:sent_at) do |backup|
  json.car { json.call(backup.patrol_car, :id, :call_sign) }
  %i[ sent_at accepted_at arrived_at released_at ].each { |step| json.set! step, backup.public_send(step)&.iso8601 }
end
