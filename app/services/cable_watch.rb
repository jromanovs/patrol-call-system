# Solid Cable reads the messages for the open pages in one thread of each
# Puma process, started by the first subscription. When the database is not
# back within the attempts of config/cable.yml, the thread ends without a word
# in the log and never starts again: no board, crew screen or strip of an SOS
# changes by itself until Puma restarts (#151). The watch looks at the thread
# and restarts Puma as bin/rails restart does, through the plugin tmp_restart
# of config/puma.rb.
class CableWatch
  PERIOD = 10.seconds
  RESTART = "tmp/restart.txt".freeze

  # Started in every process; only Puma, where the pages subscribe, gets a
  # thread to watch. nil when the pages are not updated through Solid Cable.
  def self.start(pubsub = ActionCable.server.pubsub, period: PERIOD)
    return unless pubsub.is_a?(ActionCable::SubscriptionAdapter::SolidCable)

    Thread.new do
      Thread.current.name = "cable_watch"
      loop do
        sleep period
        new(pubsub).check
      end
    end
  end

  def initialize(pubsub)
    @pubsub = pubsub
  end

  def check
    return unless stopped?

    Rails.logger.error("[CableWatch] Solid Cable stopped reading messages: pages get no updates, restarting Puma")
    FileUtils.touch(Rails.root.join(RESTART))
  rescue SystemCallError => error
    Rails.logger.error("[CableWatch] Solid Cable stopped reading messages and could not restart Puma: #{error.message}")
  end

  private

  # solid_cable 4.1.0 keeps the thread in its listener, which the first
  # subscription creates; before it there is nothing to look at.
  def stopped?
    thread = @pubsub.instance_variable_get(:@listener)&.instance_variable_get(:@thread)
    thread.present? && !thread.alive?
  end
end
