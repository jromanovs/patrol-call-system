require "rails_helper"
require "open3"

# EVT-01 ... EVT-03: bin/event-receiver stands in for the monitoring software
# that takes events. It listens on this computer, checks the signature of
# each event and says what it received; it may refuse the first few, as a
# recipient that is down does.
RSpec.describe "The event receiver" do
  include_context "without the seeded records"

  let(:port) { TCPServer.open("127.0.0.1", 0) { |server| server.addr[1] } }
  let(:system) { create(:external_system, events_url: "http://127.0.0.1:#{port}/events").tap(&:issue_api_key) }
  let(:call) { create(:alarm_call, :from_system, external_system: system, external_id: "A-2026-000417") }
  let(:car) { create(:patrol_car, call_sign: "P-12") }

  def receive(*options, secret: system.signing_secret)
    call
    Open3.popen2e(Rails.root.join("bin/event-receiver").to_s, port.to_s, "--once", *options) do |input, output, waiter|
      input.puts(secret)
      input.close
      expect(output.gets.chomp).to eq("Listening at http://127.0.0.1:#{port}/events")
      perform_enqueued_jobs(only: OutboundEventJob) { CallStep.new(call, nil).dispatch(car) }
      yield output.readlines.map(&:chomp), waiter.value
    end
  end

  def event = system.outbound_events.find_by!(kind: "call.dispatched")

  it "receives call.dispatched for the call of its system and finds the signature valid", :aggregate_failures do
    receive do |lines, status|
      expect(lines).to eq([ "Received call.dispatched of call #{call.id}, alarm A-2026-000417: signature valid" ])
      expect(status.exitstatus).to eq(0)
    end
    expect(event.delivered_at).to be_present
  end

  it "gets the event once it answers 200, after it refused it twice", :aggregate_failures do
    receive("--fail", "2") do |lines, _status|
      expect(lines).to eq([ "Answered 500 to evt_#{event.id} (call.dispatched)", "Answered 500 to evt_#{event.id} (call.dispatched)",
                            "Received call.dispatched of call #{call.id}, alarm A-2026-000417: signature valid" ])
    end
    expect(event).to have_attributes(attempts: 3, failed_at: nil)
    expect(system.exchange_records.where(kind: "call.dispatched").order(:id).pluck(:status)).to eq([ 500, 500, 200 ])
  end

  it "refuses an event signed with another secret", :aggregate_failures do
    receive(secret: "whsec_#{Base64.strict_encode64('x' * 32)}") do |lines, status|
      expect(lines.first).to eq("Answered 401 to evt_#{event.id} (call.dispatched): the signature does not match")
      expect(status.exitstatus).to eq(1)
    end
  end
end
