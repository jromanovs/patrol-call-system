# HND-12, BR-30: a period of the partner has passed; every open board shows
# the warning. Nothing else changes.
class HandoverPeriodJob < ApplicationJob
  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(handover)
    Turbo::StreamsChannel.broadcast_refresh_later_to(:board) if handover.overdue
  end
end
