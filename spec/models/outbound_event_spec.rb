require "rails_helper"

RSpec.describe OutboundEvent do
  include_context "without the seeded records"

  let(:system) { create(:external_system, name: "Demo Monitor", events_url: "https://monitor.example.test/events").tap(&:issue_api_key) }
  let(:call) { create(:alarm_call, :from_system, external_system: system, external_id: "A-2026-000417") }
  let(:car) { create(:patrol_car, call_sign: "P-12") }

  def kinds = system.outbound_events.order(:id).pluck(:kind)

  describe "the events of a call (EVT-01)" do
    it "tells each step of a call the system registered", :aggregate_failures do
      CallStep.new(call, nil).dispatch(car)
      CallStep.new(call.reload, create(:user)).accept
      CallStep.new(call.reload, create(:user)).arrive
      CallStep.new(call.reload, create(:user)).close("false_alarm", "")

      expect(kinds).to eq(%w[ call.created call.dispatched call.accepted call.arrived call.closed ])
    end

    it "tells a cancellation, and an arrival without an acceptance as the arrival alone", :aggregate_failures do
      other = create(:alarm_call, :from_system, external_system: system)
      CallStep.new(call, nil).dispatch(car)
      CallStep.new(call.reload, nil).arrive
      CallStep.new(other, nil).cancel("Client called back")

      expect(kinds).to eq(%w[ call.created call.created call.dispatched call.arrived call.cancelled ])
    end

    it "tells nothing of a call a dispatcher registered, nor of a change that is no step" do
      create(:alarm_call)
      call.update!(description: "Back door")

      expect(described_class.pluck(:kind)).to eq(%w[ call.created ])
    end

    it "gives the number of the event, its kind, its time and the call with its number of the alarm", :aggregate_failures do
      travel_to(Time.zone.local(2026, 12, 8, 16, 21, 5)) { CallStep.new(call, nil).dispatch(car) }
      event = system.outbound_events.find_by!(kind: "call.dispatched")

      expect(event.payload).to include("id" => event.id, "type" => "call.dispatched", "timestamp" => "2026-12-08T16:21:05+02:00")
      expect(event.payload["data"]["call"]).to include("id" => call.id, "external_id" => "A-2026-000417", "status" => "dispatched",
                                                       "car" => "P-12", "dispatched_at" => "2026-12-08T16:21:05+02:00")
    end

    it "sends an event after the step is saved, and never holds the step up" do
      call
      expect { CallStep.new(call, nil).dispatch(car) }.to have_enqueued_job(OutboundEventJob)
    end

    it "keeps the events of a system without an address, and sends none", :aggregate_failures do
      system.update!(events_url: nil)

      expect { call }.not_to have_enqueued_job(OutboundEventJob)
      expect(kinds).to eq(%w[ call.created ])
    end
  end

  describe "sending (EVT-02, EVT-03)" do
    let(:event) { system.outbound_events.sole }

    before { call }

    it "posts the body signed with the secret of the system and marks it delivered on 2xx", :aggregate_failures do
      sent = nil
      sent_at = Time.zone.local(2026, 12, 8, 16, 21, 5)
      allow(Webhook).to receive(:post) do |url, headers, body|
        sent = [ url, headers, body ]
        204
      end

      travel_to(sent_at) { event.deliver }

      url, headers, body = sent
      expect(url).to eq("https://monitor.example.test/events")
      expect(headers).to eq(Webhook.headers(system.signing_secret, "evt_#{event.id}", sent_at, body))
      expect(JSON.parse(body)).to eq(event.payload)
      expect(event.reload).to have_attributes(attempts: 1, delivered_at: sent_at, next_attempt_at: nil, failed_at: nil)
    end

    it "sends again at once, then after 5 s, 5 min, 30 min, 2, 5, 10, 14, 20 and 24 hours, then gives up", :aggregate_failures do
      allow(Webhook).to receive(:post).and_return(500)
      start = Time.zone.local(2026, 12, 8, 16, 0)
      waits = []

      travel_to(start) do
        11.times do
          event.deliver
          waits << (event.next_attempt_at && (event.next_attempt_at - Time.current).round)
          travel_to(event.next_attempt_at) if event.next_attempt_at
        end
      end

      expect(waits).to eq([ 0, 5, 300, 1800, 7200, 18_000, 36_000, 50_400, 72_000, 86_400, nil ])
      expect(event.reload).to have_attributes(attempts: 11, delivered_at: nil)
      expect(event.failed_at).to be_present
    end

    it "queues the next sending for its time" do
      allow(Webhook).to receive(:post).and_return(500)
      event.deliver
      travel(1.second) { event.deliver }

      expect(OutboundEventJob).to have_been_enqueued.with(event).at(event.reload.next_attempt_at)
    end

    it "records each sending with its answer, none when nobody answered (EVT-06)", :aggregate_failures do
      allow(Webhook).to receive(:post).and_return(nil, 200)
      2.times { event.deliver }

      records = system.exchange_records.order(:id).map { |record| record.slice(:direction, :kind, :status, :reference).symbolize_keys }
      expect(records).to eq([ { direction: "sent", kind: "call.created", status: nil, reference: "event #{event.id}, call #{call.id}" },
                              { direction: "sent", kind: "call.created", status: 200, reference: "event #{event.id}, call #{call.id}" } ])
    end

    it "sends nothing more of a delivered or failed event, nor while the system is inactive", :aggregate_failures do
      allow(Webhook).to receive(:post).and_return(200)
      event.deliver
      event.deliver
      expect(Webhook).to have_received(:post).once

      other = create(:alarm_call, :from_system, external_system: system)
      system.update!(active: false)
      system.outbound_events.find { |each| each.body.dig("call", "id") == other.id }.deliver
      expect(Webhook).to have_received(:post).once
    end
  end
end
