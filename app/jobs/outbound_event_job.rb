# EVT-01, EVT-03: one sending of an event; the event queues the next itself.
class OutboundEventJob < ApplicationJob
  queue_as :default
  # An event deleted with the old records needs no sending.
  discard_on ActiveJob::DeserializationError

  def perform(event) = event.deliver
end
