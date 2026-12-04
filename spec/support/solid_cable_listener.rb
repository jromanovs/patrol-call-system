# The table of messages of Solid Cable as the thread that reads it sees it
# (#151): it first refuses, as PostgreSQL does while it restarts, and then
# answers with what was broadcast. The tests put it in place of
# SolidCable::Message: that table lives only in the cable database of
# production, and rspec-rails reads the table of any model it replaces.
class FakeCableDatabase
  Message = Data.define(:id, :channel, :channel_hash, :payload)

  # refusals: how many reads fail before the database answers.
  # messages: the stream and the payload of each broadcast.
  def initialize(refusals:, messages: [])
    @refusals = refusals
    @messages = messages.map.with_index(1) do |(channel, payload), id|
      Message.new(id:, channel:, channel_hash: channel_hash_for(channel), payload:)
    end
  end

  # solid_cable 4.1.0 finds the stream of a subscription by a key the table
  # gives; the subscription and the read both ask this stand-in, so the name
  # of the stream serves.
  def channel_hash_for(channel) = channel.to_s

  def maximum(_column) = 0

  def broadcastable(_channels, _last_id)
    raise ActiveRecord::ConnectionFailed, "the database system is shutting down" if (@refusals -= 1) >= 0

    @messages
  end
end

# The adapter of production around the database the example names (let
# :database): the thread that reads is the gem's own, started by the first
# subscription and stopped at the end of the example.
module SolidCableListener
  def self.included(group)
    group.let(:server) do
      instance_double(ActionCable::Server::Base, logger: Rails.logger, mutex: Monitor.new,
                                                 event_loop: Concurrent::ImmediateExecutor.new,
                                                 config: instance_double(ActionCable::Server::Configuration, cable: {}))
    end
    group.let(:adapter) { ActionCable::SubscriptionAdapter::SolidCable.new(server) }

    group.before { stub_const("SolidCable::Message", database) }
    group.after { adapter.shutdown }
  end
end
