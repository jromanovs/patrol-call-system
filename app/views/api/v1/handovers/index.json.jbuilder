# EXP-03: the handovers of the page and the "after" of the next one.
json.handovers @handovers do |handover|
  json.call(handover, :id, :number, :call_id)
  json.partner handover.partner.name
  json.call(handover, :direction, :status)
  %i[ offered_at accepted_at dispatched_at arrived_at completed_at ended_at ].each do |step|
    json.set! step, handover.public_send(step)&.iso8601
  end
  json.outcome handover.sent? ? handover.contractor_outcome : handover.call.outcome
  json.reason handover.reason
  json.result handover.final_result
  json.partner_result handover.partner_result
end
json.next @next
