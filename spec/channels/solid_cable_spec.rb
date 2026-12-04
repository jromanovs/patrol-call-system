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
      before { described_class.configure(**Rails.application.config_for(:cable, env: "production")) }
      after { described_class.reset_configuration! }

      let(:database) { FakeCableDatabase.new(refusals: 3, messages: [ %w[board refresh] ]) }

      it "reads the messages again" do
        heard = Queue.new

        adapter.subscribe("board", ->(payload) { heard << payload })

        expect(heard.pop(timeout: 10)).to eq("refresh")
      end
    end
  end
end
