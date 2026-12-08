# HND-16: the partner refused a message about a handover; the status of the
# side that sets it is read and taken.
class HandoverSyncJob < ApplicationJob
  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(handover) = HandoverSync.new(handover).run
end
