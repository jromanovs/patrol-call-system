require "rails_helper"

# The thread of Solid Cable ends without a word when the database does not
# come back within its attempts, and a new one starts only with Puma; until
# then no open page changes by itself (#151).
RSpec.describe CableWatch do
  include SolidCableListener

  let(:watch) { described_class.new(adapter) }
  let(:restart) { Rails.root.join("tmp/restart.txt") }

  before do
    allow(FileUtils).to receive(:touch)
    allow(Rails.logger).to receive(:error)
  end

  def subscribe
    adapter.subscribe("board", ->(_payload) { })
  end

  context "when the database did not come back within the attempts of the thread" do
    let(:database) { FakeCableDatabase.new(refusals: Float::INFINITY) }

    # The thread the subscription starts ends by itself here: the database
    # never answers.
    before do
      running = Thread.list
      subscribe
      (Thread.list - running).each { |listener| listener.join(5) }
    end

    it "restarts Puma and says so in the log" do
      watch.check

      expect(FileUtils).to have_received(:touch).with(restart)
      expect(Rails.logger).to have_received(:error).with(/Solid Cable stopped reading/)
    end

    it "says in the log that Puma could not be restarted, and goes on" do
      allow(FileUtils).to receive(:touch).and_raise(Errno::EACCES, restart.to_s)

      expect { watch.check }.not_to raise_error
      expect(Rails.logger).to have_received(:error).with(/could not restart Puma/)
    end

    it "once started, restarts Puma within one period by itself" do
      thread = described_class.start(adapter, period: 0.01)
      sleep 0.2

      expect(FileUtils).to have_received(:touch).with(restart).at_least(:once)
    ensure
      thread&.kill
    end
  end

  context "when the thread reads the messages" do
    let(:database) { FakeCableDatabase.new(refusals: 0) }

    it "leaves Puma alone" do
      subscribe

      watch.check

      expect(FileUtils).not_to have_received(:touch)
    end
  end

  context "when no page has subscribed yet" do
    let(:database) { FakeCableDatabase.new(refusals: 0) }

    it "leaves Puma alone" do
      watch.check

      expect(FileUtils).not_to have_received(:touch)
    end
  end

  context "when the pages are not updated through Solid Cable" do
    let(:database) { FakeCableDatabase.new(refusals: 0) }

    it "watches nothing" do
      expect(described_class.start(ActionCable.server.pubsub)).to be_nil
    end
  end
end
