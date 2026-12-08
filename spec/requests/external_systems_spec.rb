require "rails_helper"

RSpec.describe "External systems (EXT-01, EXT-06)" do
  include_context "without the seeded records"

  let(:administrator) { create(:user, :administrator) }

  def panel = response.parsed_body.at_css("#thing-panel")

  def rows = response.parsed_body.css("table.data-table tbody tr").map { |row| row.css("td").map { |cell| cell.text.squish } }

  context "when signed in as the administrator" do
    before { sign_in_as(administrator) }

    it "opens from the account menu, among the pages of running the system" do
      get root_path

      expect(response.parsed_body.at_css("#account-menu ul[aria-labelledby='account-administration'] a[href='#{external_systems_path}']")
        .text.squish).to eq("External systems")
    end

    it "lists every system with its calls of the last 7 days, its last request and whether it is inactive",
       :aggregate_failures do
      travel_to(Time.zone.local(2026, 12, 8, 16, 22)) do
        busy = create(:external_system, name: "Demo Monitor", last_used_at: 2.minutes.ago)
        create_list(:alarm_call, 2, :from_system, external_system: busy)
        create(:external_system, name: "Test sender", active: false)
        get external_systems_path
      end

      expect(rows).to eq([ [ "Demo Monitor", "2 calls in 7 days", "08.12.2026 16:20" ],
                           [ "Test sender Inactive", "No calls", "Never" ] ])
      expect(response.parsed_body.at_css(".list-summary .count").text.squish).to eq("2 systems")
    end

    it "finds a system by its name and narrows the list to the active or the inactive ones", :aggregate_failures do
      create(:external_system, name: "Demo Monitor")
      create(:external_system, name: "Test sender", active: false)

      get external_systems_path(q: "moni")
      expect(rows.map(&:first)).to eq([ "Demo Monitor" ])
      get external_systems_path(state: "inactive")
      expect(rows.map(&:first)).to eq([ "Test sender Inactive" ])
      get external_systems_path(state: "active")
      expect(rows.map(&:first)).to eq([ "Demo Monitor" ])
    end

    it "says what to do when there is no system yet, and offers no search", :aggregate_failures do
      get external_systems_path

      expect(response.parsed_body.at_css(".empty-list").text.squish)
        .to eq("No external system yet. Add the monitoring software with New system; it gets its key at once.")
      expect(response.parsed_body.at_css("form.filters")).to be_nil
    end

    it "adds a system and shows its key once, a key that works for the API", :aggregate_failures do
      expect { post external_systems_path, params: { external_system: { name: "Demo Monitor" } } }
        .to change(ExternalSystem, :count).by(1)
      system = ExternalSystem.sole
      expect(response).to redirect_to(external_systems_path(system: system.id))

      follow_redirect!
      key = panel.at_css("#external-key").text.strip
      expect(ExternalSystem.find_by_api_key(key)).to eq(system)
      expect(response.headers["Cache-Control"]).to include("no-store")
      expect(panel.at_css(".key-box").text.squish).to include("New key of Demo Monitor. Copy it now: it is shown once")

      get external_systems_path(system: system.id)
      expect(panel.at_css("#external-key")).to be_nil
    end

    it "refuses a name another system has, at the field", :aggregate_failures do
      create(:external_system, name: "Demo Monitor")
      post external_systems_path, params: { external_system: { name: "demo monitor" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.at_css("#external_system_name_error").text.squish).to eq("Name has already been taken")
    end

    it "tells of a system in its panel: its calls, its key and the limit of its requests", :aggregate_failures do
      system = travel_to(Time.zone.local(2026, 12, 1, 9, 0)) { create(:external_system, name: "Demo Monitor").tap(&:issue_api_key) }
      travel_to(Time.zone.local(2026, 12, 8, 16, 22)) do
        create(:alarm_call, :from_system, external_system: system, received_at: 2.minutes.ago)
        get external_systems_path(system: system.id)
      end

      facts = panel.css("dl.details > div").to_h { |fact| [ fact.at_css("dt").text.squish, fact.at_css("dd").text.squish ] }
      expect(facts).to eq("Calls" => "1 in 7 days, the last at 08.12.2026 16:20", "Key" => "Issued 01.12.2026 09:00, shown once",
                          "Requests" => "At most 60 a minute", "Last request" => "Never")
      expect(panel.css(".panel-bar .button").map { |button| button.text.squish })
        .to eq([ "Edit", "Issue a new key", "Make inactive" ])
    end

    it "issues a new key that replaces the old one at once, and says so", :aggregate_failures do
      system = create(:external_system)
      old = system.issue_api_key

      post key_external_system_path(system)
      follow_redirect!

      expect(ExternalSystem.find_by_api_key(old)).to be_nil
      expect(ExternalSystem.find_by_api_key(panel.at_css("#external-key").text.strip)).to eq(system)
      expect(panel.at_css(".key-box").text.squish).to include("The key issued before no longer works.")
    end

    it "says nothing of a key before the first one" do
      post external_systems_path, params: { external_system: { name: "Demo Monitor" } }
      follow_redirect!

      expect(panel.at_css(".key-box").text.squish).not_to include("issued before")
    end

    it "renames a system", :aggregate_failures do
      system = create(:external_system, name: "Demo Monitor")
      patch external_system_path(system), params: { external_system: { name: "Demo Monitor 2" } }

      expect(response).to redirect_to(external_systems_path(system: system.id))
      expect(system.reload.name).to eq("Demo Monitor 2")
    end

    it "makes a system inactive, which refuses its key, and active again", :aggregate_failures do
      system = create(:external_system)
      key = system.issue_api_key

      patch external_system_path(system), params: { external_system: { active: "0" } }
      expect(ExternalSystem.find_by_api_key(key)).to be_nil
      follow_redirect!
      expect(panel.css(".panel-bar .button").map { |button| button.text.squish }).to include("Make active")

      patch external_system_path(system), params: { external_system: { active: "1" } }
      expect(ExternalSystem.find_by_api_key(key)).to eq(system)
    end

    it "deletes a system without calls, and keeps one with calls, saying why (BR-9)", :aggregate_failures do
      idle = create(:external_system)
      busy = create(:external_system)
      create(:alarm_call, :from_system, external_system: busy)

      delete external_system_path(idle)
      expect(response).to redirect_to(external_systems_path)
      delete external_system_path(busy)
      expect(flash[:alert]).to eq("External system has 1 call and cannot be deleted; make it inactive instead")
      expect(ExternalSystem.all).to eq([ busy ])
    end

    it "offers Delete only for a system without calls" do
      busy = create(:external_system, active: false)
      create(:alarm_call, :from_system, external_system: busy)
      get external_systems_path(system: busy.id)

      expect(panel.css(".panel-bar .button").map { |button| button.text.squish }).to eq([ "Edit", "Issue a new key", "Make active" ])
    end

    it "sets whether a call from an external system sends the nearest free car by itself (EXT-06)", :aggregate_failures do
      get external_systems_path
      expect(response.parsed_body.at_css(".auto-dispatch").text.squish)
        .to include("A call from an external system sends the nearest free car by itself", "Off: the dispatcher sends the car.")

      patch settings_auto_dispatch_path, params: { auto_dispatch: "1" }
      expect(response).to redirect_to(external_systems_path)
      expect(flash[:notice]).to eq("A call from an external system now sends the nearest free car by itself.")
      expect(Setting.current.auto_dispatch).to be(true)

      follow_redirect!
      expect(response.parsed_body.at_css(".auto-dispatch").text.squish)
        .to include("On: the system sends the nearest free car; the dispatcher may cancel the call.")
      patch settings_auto_dispatch_path, params: { auto_dispatch: "0" }
      expect([ flash[:notice], Setting.current.auto_dispatch ]).to eq([ "A call from an external system now waits for the dispatcher.", false ])
    end
  end

  context "when signed in as a dispatcher" do
    before { sign_in_as(create(:user)) }

    it "refuses every page and change of external systems, and the setting", :aggregate_failures do
      system = create(:external_system)
      key = system.issue_api_key

      [ [ :get, external_systems_path ], [ :post, external_systems_path ], [ :post, key_external_system_path(system) ],
        [ :patch, external_system_path(system) ], [ :delete, external_system_path(system) ],
        [ :patch, settings_auto_dispatch_path ] ].each do |method, path|
        public_send(method, path)
        expect(flash[:alert]).to eq("Not allowed for your role"), "#{method} #{path}"
      end
      expect([ ExternalSystem.find_by_api_key(key), Setting.current.auto_dispatch ]).to eq([ system, false ])
    end
  end
end
