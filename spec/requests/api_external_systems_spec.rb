require "rails_helper"

RSpec.describe "API of an external system (EXT-02 ... EXT-06, BR-25, BR-33)" do
  include_context "without the seeded records"

  let(:system) { create(:external_system, name: "Demo Monitor") }
  let(:key) { system.issue_api_key }
  let!(:site) do
    create(:guarded_site, name: "Demo Office 5", site_ref: "88-0417",
                          address: create(:address, latitude: 56.9496, longitude: 24.1052))
  end
  let(:alarm) { { external_id: "A-2026-000417", site_ref: "88-0417", alarm_type: "intrusion", sensor_zone: 3 } }

  before { Api::V1::BaseController::COUNTS.clear }

  def send_as_system(method, path, body = {}, with: key)
    public_send(method, path, params: body.to_json,
                              headers: { "Authorization" => "Bearer #{with}", "Content-Type" => "application/json" })
    response.body.empty? ? nil : response.parsed_body
  end

  describe "a call registered (EXT-02)" do
    it "answers 201 with a call of the origin system, at the site of its number, with nobody who registered it",
       :aggregate_failures do
      body = travel_to(Time.zone.local(2026, 12, 8, 10, 0)) do
        send_as_system(:post, api_v1_calls_path, alarm.merge(received_at: "2026-12-08T09:59:30+02:00", site_ref: "88-0417"))
      end

      expect(response).to have_http_status(:created)
      expect(body).to include("kind" => "alarm", "status" => "pending", "origin" => "system", "external_system" => "Demo Monitor",
                              "external_id" => "A-2026-000417", "registered_by" => nil, "priority" => "high")
      expect(Call.find(body["id"])).to have_attributes(guarded_site: site, external_system: system,
                                                       received_at: Time.zone.local(2026, 12, 8, 9, 59, 30))
      expect(system.reload.last_used_at).to eq(Time.zone.local(2026, 12, 8, 10, 0))
    end

    it "finds the site by its number in any letter case" do
      site.update!(site_ref: "ab-0417")
      body = send_as_system(:post, api_v1_calls_path, alarm.merge(site_ref: "AB-0417"))

      expect(Call.find(body["id"]).guarded_site).to eq(site)
    end

    it "takes neither the origin, nor a user, nor a site of its own choice from the body", :aggregate_failures do
      other = create(:guarded_site)
      body = send_as_system(:post, api_v1_calls_path,
                            alarm.merge(origin: "user", registered_by_id: create(:user).id, guarded_site_id: other.id, status: "closed"))

      expect(Call.find(body["id"])).to have_attributes(origin: "system", registered_by: nil, guarded_site: site, status: "pending")
    end

    it "refreshes every open board, as a call from the form does (API-08)" do
      allow(Turbo::StreamsChannel).to receive(:broadcast_refresh_later_to)
      send_as_system(:post, api_v1_calls_path, alarm)

      expect(Turbo::StreamsChannel).to have_received(:broadcast_refresh_later_to).with(:board, any_args)
    end
  end

  describe "the same alarm sent again (EXT-03, BR-25)" do
    it "answers 200 with the call registered before, and creates and changes nothing", :aggregate_failures do
      first = send_as_system(:post, api_v1_calls_path, alarm)
      again = send_as_system(:post, api_v1_calls_path, alarm.merge(alarm_type: "fire", sensor_zone: 9, site_ref: "nobody"))

      expect(response).to have_http_status(:ok)
      expect(again).to eq(first)
      expect(Call.count).to eq(1)
      expect(Call.sole).to have_attributes(alarm_type: "intrusion", sensor_zone: 3)
    end

    it "registers the same number from another system as a call of its own" do
      send_as_system(:post, api_v1_calls_path, alarm)
      send_as_system(:post, api_v1_calls_path, alarm, with: create(:external_system).issue_api_key)

      expect([ response.status, Call.count ]).to eq([ 201, 2 ])
    end
  end

  describe "a wrong call (EXT-04)" do
    it "answers 422 with an error for each wrong field and creates nothing", :aggregate_failures do
      body = send_as_system(:post, api_v1_calls_path, alarm.merge(external_id: "", site_ref: "99-9999", received_at: 1.hour.from_now.iso8601))

      expect(response).to have_http_status(:unprocessable_content)
      expect(body["errors"]).to eq(
        "external_id" => [ "Number of the alarm can't be blank" ],
        "site_ref" => [ "Number in the monitoring software 99-9999: no site has this number" ],
        "received_at" => [ "Time received cannot be in the future" ]
      )
      expect(Call.count).to eq(0)
    end

    it "answers 422 without a number of the site" do
      body = send_as_system(:post, api_v1_calls_path, alarm.except(:site_ref))

      expect(body["errors"]).to eq("site_ref" => [ "Number in the monitoring software can't be blank" ])
    end

    it "answers 422 for a site whose contract is suspended (BR-1)", :aggregate_failures do
      site.update!(contract_status: :suspended)
      body = send_as_system(:post, api_v1_calls_path, alarm)

      expect(response).to have_http_status(:unprocessable_content)
      expect(body["errors"]).to eq("base" => [ "Contract #{site.contract_number} is suspended — call cannot be registered" ])
    end
  end

  describe "what the key may not do (EXT-05, BR-13)" do
    let(:own) { Call.find(send_as_system(:post, api_v1_calls_path, alarm)["id"]) }

    it "reads the call it registered" do
      body = send_as_system(:get, api_v1_call_path(own))

      expect([ response.status, body["id"] ]).to eq([ 200, own.id ])
    end

    it "answers 403 to every other request", :aggregate_failures do
      other = create(:alarm_call)
      car = create(:patrol_car)
      requests = [ [ :get, api_v1_calls_path ], [ :get, api_v1_call_path(other) ], [ :patch, api_v1_call_path(own) ],
                   [ :delete, api_v1_call_path(own) ], [ :post, api_v1_call_dispatch_path(own), { patrol_car_id: car.id } ],
                   [ :post, api_v1_call_cancel_path(own) ], [ :get, api_v1_sites_path ], [ :post, api_v1_sites_path ],
                   [ :get, api_v1_patrol_cars_path ], [ :get, api_v1_statistics_path ], [ :get, api_v1_addresses_path(q: "Riga") ] ]

      answers = requests.map { |method, path, body| [ send_as_system(method, path, body || {}), response.status ] }

      expect(answers.uniq).to eq([ [ { "error" => "Not allowed for an external system" }, 403 ] ])
      expect(own.reload).to have_attributes(status: "pending", patrol_car: nil)
    end

    it "answers 401 to the key of an inactive system, and to a key no longer in force", :aggregate_failures do
      old = key
      system.issue_api_key
      send_as_system(:post, api_v1_calls_path, alarm, with: old)
      expect(response).to have_http_status(:unauthorized)

      system.update!(active: false)
      send_as_system(:post, api_v1_calls_path, alarm, with: system.issue_api_key)
      expect([ response.status, Call.count ]).to eq([ 401, 0 ])
    end
  end

  describe "the limit of requests (BR-33)" do
    it "answers 429 to the 61st request within a minute with one key, and counts another key apart", :aggregate_failures do
      travel_to(Time.zone.local(2026, 12, 8, 10, 0)) do
        statuses = Array.new(61) { |number| send_as_system(:post, api_v1_calls_path, alarm.merge(external_id: "A-#{number}")).then { response.status } }
        expect(statuses.tally).to eq(201 => 60, 429 => 1)

        send_as_system(:post, api_v1_calls_path, alarm.merge(external_id: "B-1"), with: create(:external_system).issue_api_key)
        expect(response).to have_http_status(:created)
      end
      travel_to(Time.zone.local(2026, 12, 8, 10, 1, 1)) do
        send_as_system(:post, api_v1_calls_path, alarm.merge(external_id: "A-61"))
        expect(response).to have_http_status(:created)
      end
    end

    it "leaves the keys of users without this limit" do
      user = create(:user)
      statuses = Array.new(61) { api_get(api_v1_sites_path, user:).then { response.status } }

      expect(statuses.uniq).to eq([ 200 ])
    end
  end

  describe "the nearest free car sent by itself (EXT-06)" do
    let(:near) { create(:patrol_car, call_sign: "P-03", position_source: :traccar) }

    before do
      create(:car_position, patrol_car: create(:patrol_car, call_sign: "P-01", position_source: :traccar), latitude: 57.1, longitude: 24.3)
      create(:car_position, patrol_car: near, latitude: 56.9496, longitude: 24.1482)
    end

    it "is not sent while the setting is off: the call waits" do
      body = send_as_system(:post, api_v1_calls_path, alarm)

      expect([ body["status"], body["car"] ]).to eq([ "pending", nil ])
    end

    it "is sent at once while the setting is on, with nobody who dispatched it", :aggregate_failures do
      Setting.current.update!(auto_dispatch: true)
      body = send_as_system(:post, api_v1_calls_path, alarm)

      expect(response).to have_http_status(:created)
      expect(Call.find(body["id"])).to have_attributes(status: "dispatched", patrol_car: near, dispatched_by: nil)
      expect(near.reload.status).to eq("dispatched")
      expect(body).to include("status" => "dispatched", "dispatched_by" => nil)
    end

    it "lets the call wait for the dispatcher when no car is free", :aggregate_failures do
      Setting.current.update!(auto_dispatch: true)
      PatrolCar.find_each { |car| car.update!(status: :out_of_service) }
      body = send_as_system(:post, api_v1_calls_path, alarm)

      expect([ response.status, body["status"] ]).to eq([ 201, "pending" ])
    end

    it "sends no car to a call a dispatcher registers" do
      Setting.current.update!(auto_dispatch: true)
      body = api_send(:post, api_v1_calls_path, user: create(:user), body: { guarded_site_id: site.id, alarm_type: "fire", sensor_zone: 1 })

      expect(body["status"]).to eq("pending")
    end
  end
end
