require "rails_helper"

# API-12: openapi.yaml describes the API as the application routes it and
# answers it. Rails routes PUT to the action of PATCH; the file names PATCH.
RSpec.describe "The description of the API (API-12)" do
  include_context "without the seeded records"

  let(:description) { YAML.safe_load_file(Rails.root.join("openapi.yaml")) }
  let(:administrator) { create(:user, :administrator) }

  def routed
    Rails.application.routes.routes.filter_map do |route|
      path = route.path.spec.to_s.delete_suffix("(.:format)")
      next unless path.start_with?("/api/v1/") && route.verb != "PUT"

      [ route.verb.downcase, path.gsub(/:(\w+)/, '{\1}') ]
    end.uniq.sort
  end

  def described
    description.fetch("paths").flat_map { |path, operations| (operations.keys - %w[ parameters ]).map { |method| [ method, path ] } }.sort
  end

  def resolve(schema)
    return schema unless schema.is_a?(Hash) && schema.key?("$ref")

    description.dig(*schema["$ref"].delete_prefix("#/").split("/"))
  end

  # The fields an answer has against those its schema names, object by
  # object; a list is held to its first item, and an object whose fields
  # are values of an enumeration names none.
  def differences(body, schema, where = "")
    schema = resolve(schema)
    case body
    when Hash
      named = schema&.fetch("properties", nil) or return []
      own = body.keys.sort == named.keys.sort ? [] : [ "#{where}: #{body.keys.sort} against #{named.keys.sort}" ]
      own + body.flat_map { |key, value| named[key] ? differences(value, named[key], "#{where}.#{key}") : [] }
    when Array then body.first ? differences(body.first, resolve(schema)&.fetch("items", nil), "#{where}[]") : []
    else []
    end
  end

  def held(answers)
    answers.flat_map do |method, path, status, body|
      response = description.dig("paths", path, method, "responses", status.to_s)
      next [ "#{method} #{path}: #{status} is not named" ] unless response

      differences(body, response.dig("content", "application/json", "schema"), "#{method} #{path} #{status}")
    end
  end

  it "describes every address and method of /api/v1, and no other" do
    expect(described).to eq(routed)
  end

  it "finds a field of an answer the file does not name, and a status it does not name", :aggregate_failures do
    expect(differences({ "id" => 1, "colour" => "red" }, { "$ref" => "#/components/schemas/Error" }, "car"))
      .to eq([ 'car: ["colour", "id"] against ["error"]' ])
    expect(held([ [ "get", "/api/v1/sites", 418, nil ] ])).to eq([ "get /api/v1/sites: 418 is not named" ])
  end

  it "is OpenAPI 3.1 and names the key every address takes", :aggregate_failures do
    expect(description["openapi"]).to start_with("3.1")
    expect(description.dig("components", "securitySchemes", "key")).to eq("type" => "http", "scheme" => "bearer")
    expect(description["security"]).to eq([ { "key" => [] } ])
  end

  describe "the answers of the requests" do
    let(:site) { create(:guarded_site) }
    let(:car) { create(:patrol_car, call_sign: "P-12") }
    let(:system) { create(:external_system).tap { |system| site.update!(site_ref: "88-0417") } }

    def answers = (@answers ||= [])

    def ask(method, path, template, body = nil, key: administrator.issue_api_key)
      headers = { "Content-Type" => "application/json" }
      headers["Authorization"] = "Bearer #{key}" if key
      public_send(method, path, params: body&.to_json, headers:)
      answers << [ method.to_s, template, response.status, response.body.empty? ? nil : response.parsed_body ]
      response.body.empty? ? nil : response.parsed_body
    end

    def site_fields
      { number: "00000701", contract_number: "C-00701", name: "API Office", client_name: "Example Api Ltd",
        address_id: create(:address).id, site_type: "office", district: "centre", keyholder_phone: "+37100000701",
        contract_start_date: "2026-10-01" }
    end

    it "gives and keeps the sites as the file says" do
      ask(:get, "/api/v1/sites", "/api/v1/sites", key: nil)
      ask(:get, "/api/v1/sites?q=#{site.name}", "/api/v1/sites")
      new_site = ask(:post, "/api/v1/sites", "/api/v1/sites", site_fields)
      ask(:post, "/api/v1/sites", "/api/v1/sites", { name: "" })
      ask(:get, "/api/v1/sites/#{site.id}", "/api/v1/sites/{id}")
      ask(:get, "/api/v1/sites/0", "/api/v1/sites/{id}")
      ask(:patch, "/api/v1/sites/#{site.id}", "/api/v1/sites/{id}", { name: "Office West" })
      ask(:patch, "/api/v1/sites/#{site.id}", "/api/v1/sites/{id}", { name: "" })
      create(:alarm_call, guarded_site: site)
      ask(:delete, "/api/v1/sites/#{site.id}", "/api/v1/sites/{id}")
      ask(:delete, "/api/v1/sites/#{new_site['id']}", "/api/v1/sites/{id}")

      expect(held(answers)).to eq([])
    end

    it "gives and keeps the cars, and gives the statistics and the addresses as the file says" do
      ask(:get, "/api/v1/patrol_cars", "/api/v1/patrol_cars")
      new_car = ask(:post, "/api/v1/patrol_cars", "/api/v1/patrol_cars",
                    { call_sign: "P-70", plate_number: "ZZ-0070", model: "Skoda Octavia", crew_size: 2, district: "centre" })
      ask(:post, "/api/v1/patrol_cars", "/api/v1/patrol_cars", { call_sign: "x" })
      ask(:get, "/api/v1/patrol_cars/#{car.id}", "/api/v1/patrol_cars/{id}")
      ask(:patch, "/api/v1/patrol_cars/#{car.id}", "/api/v1/patrol_cars/{id}", { model: "Toyota Corolla" })
      ask(:patch, "/api/v1/patrol_cars/#{car.id}", "/api/v1/patrol_cars/{id}", { crew_size: 9 })
      ask(:delete, "/api/v1/patrol_cars/#{new_car['id']}", "/api/v1/patrol_cars/{id}")
      ask(:get, "/api/v1/statistics", "/api/v1/statistics")
      ask(:get, "/api/v1/statistics?top=0", "/api/v1/statistics")
      ask(:get, "/api/v1/addresses?q=jek", "/api/v1/addresses")
      ask(:get, "/api/v1/addresses?q=j", "/api/v1/addresses")

      expect(held(answers)).to eq([])
    end

    it "gives and keeps the calls as the file says" do
      call = ask(:post, "/api/v1/calls", "/api/v1/calls", { guarded_site_id: site.id, alarm_type: "fire", sensor_zone: 1 })
      ask(:post, "/api/v1/calls", "/api/v1/calls", { guarded_site_id: site.id })
      ask(:get, "/api/v1/calls", "/api/v1/calls")
      ask(:get, "/api/v1/calls?from=2026-12-02&to=2026-12-01", "/api/v1/calls")
      ask(:get, "/api/v1/calls/#{call['id']}", "/api/v1/calls/{id}")
      ask(:patch, "/api/v1/calls/#{call['id']}", "/api/v1/calls/{id}", { description: "Back door" })
      ask(:patch, "/api/v1/calls/#{call['id']}", "/api/v1/calls/{id}", { sensor_zone: 0 })
      ask(:delete, "/api/v1/calls/#{call['id']}", "/api/v1/calls/{id}")

      expect(held(answers)).to eq([])
    end

    it "takes the steps of a call as the file says" do
      call = create(:alarm_call, guarded_site: site)
      ask(:post, "/api/v1/calls/#{call.id}/accept", "/api/v1/calls/{id}/accept")
      ask(:post, "/api/v1/calls/#{call.id}/dispatch", "/api/v1/calls/{id}/dispatch")
      ask(:post, "/api/v1/calls/#{call.id}/dispatch", "/api/v1/calls/{id}/dispatch", { patrol_car_id: car.id })
      other = create(:alarm_call, guarded_site: site)
      ask(:post, "/api/v1/calls/#{other.id}/dispatch", "/api/v1/calls/{id}/dispatch", { patrol_car_id: car.id })
      ask(:post, "/api/v1/calls/#{call.id}/accept", "/api/v1/calls/{id}/accept")
      ask(:post, "/api/v1/calls/#{call.id}/arrival", "/api/v1/calls/{id}/arrival")
      ask(:post, "/api/v1/calls/#{call.id}/close", "/api/v1/calls/{id}/close", { outcome: "false_alarm", note: "Door shut" })
      ask(:post, "/api/v1/calls/#{other.id}/cancel", "/api/v1/calls/{id}/cancel", { reason: "Client called back" })

      expect(held(answers)).to eq([])
    end

    it "gives the call-outs of partners as the file says (EXP-03)" do
      create(:handover, status: :completed, arrived_at: 1.minute.ago, contractor_outcome: :false_alarm)
      create(:handover, status: :recalled, ended_at: 1.minute.ago, reason: "Our car is closer")
      first = ask(:get, "/api/v1/handovers?limit=1", "/api/v1/handovers")
      ask(:get, "/api/v1/handovers?after=#{first['next']}&result=recalled", "/api/v1/handovers")
      ask(:get, "/api/v1/handovers", "/api/v1/handovers", key: system.issue_api_key)

      expect(held(answers)).to eq([])
    end

    it "takes the calls of an external system and gives its events as the file says" do
      key = system.issue_api_key
      alarm = { external_id: "A-1", site_ref: "88-0417", alarm_type: "intrusion", sensor_zone: 3 }
      call = ask(:post, "/api/v1/calls", "/api/v1/calls", alarm, key:)
      ask(:post, "/api/v1/calls", "/api/v1/calls", alarm, key:)
      ask(:get, "/api/v1/calls/#{call['id']}", "/api/v1/calls/{id}", key:)
      ask(:get, "/api/v1/sites", "/api/v1/sites", key:)
      ask(:get, "/api/v1/events?after=0", "/api/v1/events", key:)
      ask(:get, "/api/v1/events?after=x", "/api/v1/events", key:)
      ask(:get, "/api/v1/events", "/api/v1/events")

      expect(held(answers)).to eq([])
    end
  end
end
