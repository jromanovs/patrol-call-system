require "rails_helper"

RSpec.describe "Events of an external system (EVT-05, EVT-06)" do
  include_context "without the seeded records"

  let(:system) { create(:external_system, name: "Demo Monitor") }
  let(:key) { system.issue_api_key }

  before { Api::V1::BaseController::COUNTS.clear }

  def as_system(method, path, body = nil, with: key)
    public_send(method, path, params: body&.to_json,
                              headers: { "Authorization" => "Bearer #{with}", "Content-Type" => "application/json" })
    response.parsed_body
  end

  describe "GET /api/v1/events (EVT-05)" do
    let!(:events) { Array.new(3) { create(:outbound_event, external_system: system) } }

    it "gives the later events of the system in order, and the number to ask from next", :aggregate_failures do
      create(:outbound_event)
      body = as_system(:get, api_v1_events_path(after: events.first.id))

      expect(response).to have_http_status(:ok)
      expect(body["events"].pluck("id")).to eq(events.drop(1).map(&:id))
      expect(body["events"].first).to eq(events.second.payload)
      expect(body["after"]).to eq(events.last.id)
    end

    it "gives all from the first without a number, and the same number again when nothing is later", :aggregate_failures do
      expect(as_system(:get, api_v1_events_path)["events"].size).to eq(3)
      expect(as_system(:get, api_v1_events_path(after: events.last.id))).to eq("events" => [], "after" => events.last.id)
    end

    it "gives 100 at most" do
      now = Time.current
      OutboundEvent.insert_all!(Array.new(100) do
        { external_system_id: system.id, kind: "call.created", body: { "call" => { "id" => 1 } }, created_at: now, updated_at: now }
      end)

      expect(as_system(:get, api_v1_events_path(after: 0))["events"].size).to eq(100)
    end

    it "refuses a number that is not whole" do
      body = as_system(:get, api_v1_events_path(after: "x"))

      expect([ response.status, body ]).to eq([ 422, { "errors" => { "after" => [ "must be a whole number of 0 or more" ] } } ])
    end

    it "is not for the key of a user" do
      api_get(api_v1_events_path, user: create(:user))

      expect([ response.status, response.parsed_body ]).to eq([ 403, { "error" => "Not allowed for your role" } ])
    end
  end

  describe "the record of what the system asked (EVT-06)" do
    def received = system.exchange_records.order(:id).map { |record| record.slice(:direction, :kind, :status, :reference).symbolize_keys }

    it "records a call registered, the same call read again and its events read", :aggregate_failures do
      site = create(:guarded_site, site_ref: "88-0417")
      call_id = as_system(:post, api_v1_calls_path, { external_id: "A-1", site_ref: site.site_ref, alarm_type: "fire", sensor_zone: 1 })["id"]
      as_system(:get, api_v1_call_path(call_id))
      as_system(:get, api_v1_events_path(after: 0))

      expect(received).to eq([ { direction: "received", kind: "POST /api/v1/calls", status: 201, reference: "call #{call_id}, alarm A-1" },
                               { direction: "received", kind: "GET /api/v1/calls/{id}", status: 200, reference: "call #{call_id}" },
                               { direction: "received", kind: "GET /api/v1/events", status: 200, reference: "after 0" } ])
    end

    it "records a refused and a limited request too", :aggregate_failures do
      as_system(:get, api_v1_sites_path)
      travel_to(Time.zone.local(2026, 12, 8, 10, 0)) { 61.times { as_system(:get, api_v1_events_path) } }

      expect(received.first).to eq(direction: "received", kind: "GET /api/v1/sites", status: 403, reference: nil)
      expect(received.last).to include(kind: "GET /api/v1/events", status: 429)
    end

    it "records nothing for the key of a user" do
      api_get(api_v1_sites_path, user: create(:user))

      expect(ExchangeRecord.count).to eq(0)
    end
  end
end
