require "rails_helper"

# The board, the crew screen and the strips of an SOS get their changes
# through Solid Cable: one thread in each Puma process reads the messages
# from the cable database. When a read fails, the thread tries again as often
# as reconnect_attempts says, by default once at once, and then ends without
# a word in the log; no new one starts before Puma restarts (#151).
RSpec.describe SolidCable do
  describe "the thread that reads the messages while PostgreSQL restarts" do
    let(:production) { YAML.safe_load_file(Rails.root.join("config/cable.yml"), aliases: true).fetch("production") }

    it "waits for the database at least five minutes before it stops reading" do
      expect(production.fetch("reconnect_attempts", [ 0 ]).sum).to be >= 5.minutes.to_i
    end

    context "when the database refuses three reads and then answers" do
      include SolidCableListener

      # The thread takes its settings from the production block of
      # config/cable.yml; after the example the gem reads those of test again.
      after { described_class.reset_configuration! }

      let(:database) { FakeCableDatabase.new(refusals: 3, messages: [ %w[board refresh] ]) }

      # The thread notes the waits the settings give it instead of waiting.
      let(:waits) { Queue.new }

      before do
        described_class.configure(**Rails.application.config_for(:cable, env: "production"))
        noted = waits
        stub_const("ActionCable::SubscriptionAdapter::SolidCable::Listener", Class.new(ActionCable::SubscriptionAdapter::SolidCable::Listener) do
          define_method(:sleep) { |seconds| seconds < 1 ? super(seconds) : noted << seconds }
        end)
      end

      it "waits as the settings say and reads the messages again", :aggregate_failures do
        heard = Queue.new

        adapter.subscribe("board", ->(payload) { heard << payload })

        expect(heard.pop(timeout: 10)).to eq("refresh")
        expect(Array.new(waits.size) { waits.pop }).to eq([ 1, 2 ])
      end
    end
  end
end
