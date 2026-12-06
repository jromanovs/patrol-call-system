require "rails_helper"

# #182: sites, cars and users open in a panel beside their list, which ends
# with a bar of commands; the command that adds stands at the right end of the
# title line of the list.
RSpec.describe "Panels of sites, cars and users" do
  include_context "without the seeded records"

  let(:dispatcher) { create(:user, name: "Night Dispatcher") }

  before { sign_in_as(dispatcher) }

  def body(path)
    get path
    response.parsed_body
  end

  def bar(page) = page.css("#thing-panel .panel-bar a, #thing-panel .panel-bar button, #thing-panel .panel-bar input[type=submit]")
                      .map { |command| (command["value"] || command.text).squish }

  def far_end(page) = page.at_css("#thing-panel .panel-bar .panel-bar-end")&.then { |command| (command["value"] || command.text).squish }

  describe "sites" do
    let(:site) { create(:guarded_site, name: "Warehouse No. 3", contract_number: "C-90021") }

    it "puts New site at the right end of the title line of the list" do
      heading = body(guarded_sites_path).at_css(".page-heading")

      expect([ heading.element_children.last.name, heading.element_children.last.text.squish ]).to eq([ "a", "New site" ])
    end

    it "opens a site in the panel beside the list, by an address that names it", :aggregate_failures do
      site
      row = body(guarded_sites_path).at_css("table a.thing-link")
      expect([ row["href"], row["data-turbo-action"] ]).to eq([ guarded_sites_path(site: site.id), "replace" ])

      page = body(guarded_sites_path(site: site.id))
      expect(page.at_css("#thing-panel h2").text.squish).to eq("#{site.number} Warehouse No. 3")
      expect(page.at_css("table.data-table")).to be_present
      expect(page.at_css("tr[aria-current=true] a.thing-link")["data-thing"]).to eq(site.id.to_s)
      expect(body(guarded_site_path(site)).at_css("#thing-panel h2").text.squish).to eq("#{site.number} Warehouse No. 3")
    end

    it "offers Suspend the contract in place of Delete for a site with calls, and suspends it", :aggregate_failures do
      create_list(:alarm_call, 2, guarded_site: site)
      page = body(guarded_sites_path(site: site.id))

      expect(bar(page)).to eq([ "Edit", "Suspend the contract" ])
      expect(far_end(page)).to eq("Suspend the contract")
      expect(page.at_css("#thing-panel").text.squish).to include("2 calls", "All 2 calls of the site")

      patch guarded_site_path(site), params: { guarded_site: { contract_status: "suspended" } }
      expect(response).to redirect_to(guarded_site_path(site))
      expect(site.reload).to be_suspended
      expect(bar(body(guarded_sites_path(site: site.id)))).to eq([ "Edit" ])
    end

    it "asks before it deletes a site without calls, with Keep the site first", :aggregate_failures do
      page = body(guarded_sites_path(site: site.id))
      expect(bar(page)).to eq([ "Edit", "Delete" ])
      expect(page.at_css("#thing-panel .panel-bar-end")["href"]).to eq(guarded_sites_path(site: site.id, ask: "delete"))

      page = body(guarded_sites_path(site: site.id, ask: "delete"))
      ask = page.at_css("#thing-panel .panel-ask")
      expect(ask.next_element["class"]).to include("panel-bar")
      expect(ask.text.squish).to eq("Delete the site Warehouse No. 3? Its record and its contract C-90021 are removed. " \
                                    "This cannot be undone.")
      expect(bar(page)).to eq([ "Keep the site", "Delete the site" ])
      expect(page.at_css("#thing-panel .panel-bar a")["href"]).to eq(guarded_sites_path(site: site.id))
      expect(page.at_css("#thing-panel .panel-bar form")["action"]).to eq(guarded_site_path(site))
    end

    it "opens the form in the panel with Save site and Cancel in the bar, and New site not available", :aggregate_failures do
      page = body(edit_guarded_site_path(site))

      expect(page.at_css("#thing-panel form h2").text.squish).to eq("Edit site")
      expect(bar(page)).to eq([ "Save site", "Cancel" ])
      expect(page.at_css("#thing-panel .panel-bar a")["href"]).to eq(guarded_sites_path(site: site.id))
      expect(page.at_css(".page-heading .add[aria-disabled=true]").text.squish).to eq("New site")
      expect(page.at_css(".page-heading a.add")).to be_nil
      expect(bar(body(new_guarded_site_path))).to eq([ "Create site", "Cancel" ])
    end

    it "says the rule at a wrong contract number, puts the focus in it and saves nothing", :aggregate_failures do
      patch guarded_site_path(site), params: { guarded_site: { contract_number: "C-9002", name: "" } }

      expect(response).to have_http_status(:unprocessable_content)
      field = response.parsed_body.at_css("#guarded_site_contract_number")
      expect([ field["aria-invalid"], field["autofocus"] ]).to eq([ "true", "autofocus" ])
      expect(response.parsed_body.at_css("#guarded_site_name")["autofocus"]).to be_nil
      expect(response.parsed_body.at_css("#thing-panel h2").text.squish).to eq("Edit site")
      expect(site.reload.contract_number).to eq("C-90021")
    end
  end

  describe "cars" do
    let(:car) { create(:patrol_car, call_sign: "P-12") }

    it "puts New car at the right end of the title line, and opens a car in the panel", :aggregate_failures do
      car
      page = body(patrol_cars_path)
      expect(page.at_css(".page-heading").element_children.last.text.squish).to eq("New car")
      expect(page.at_css("table a.thing-link")["href"]).to eq(patrol_cars_path(car: car.id))

      expect(body(patrol_car_path(car)).at_css("#thing-panel h2").text.squish).to eq("P-12")
    end

    it "offers Put out of service in place of Delete for a car with calls, and puts it out of service", :aggregate_failures do
      create(:alarm_call).update_columns(patrol_car_id: car.id, status: Call.statuses[:closed])

      expect(bar(body(patrol_cars_path(car: car.id)))).to eq([ "Edit", "Put out of service" ])
      patch patrol_car_path(car), params: { patrol_car: { status: "out_of_service" } }
      expect(car.reload).to be_out_of_service
      expect(bar(body(patrol_cars_path(car: car.id)))).to eq([ "Edit" ])
    end

    it "asks before it deletes a car without calls, with Keep the car first", :aggregate_failures do
      expect(bar(body(patrol_cars_path(car: car.id)))).to eq([ "Edit", "Delete" ])

      page = body(patrol_cars_path(car: car.id, ask: "delete"))
      expect(page.at_css("#thing-panel .panel-ask").text.squish).to start_with("Delete the car P-12?")
      expect(bar(page)).to eq([ "Keep the car", "Delete the car" ])
    end

    it "says the rule at a wrong call sign, puts the focus in it and saves nothing", :aggregate_failures do
      patch patrol_car_path(car), params: { patrol_car: { call_sign: "p12" } }

      field = response.parsed_body.at_css("#patrol_car_call_sign")
      expect([ response.status, field["aria-invalid"], field["autofocus"] ]).to eq([ 422, "true", "autofocus" ])
      expect(bar(response.parsed_body)).to eq([ "Save car", "Cancel" ])
      expect(car.reload.call_sign).to eq("P-12")
    end
  end

  describe "users" do
    let(:administrator) { create(:user, :administrator) }
    let(:user) { create(:user, name: "Demo Dispatcher Ozolina") }

    before { sign_in_as(administrator) }

    it "puts New user at the right end of the title line, and opens a user in the panel", :aggregate_failures do
      user
      page = body(users_path)
      expect(page.at_css(".page-heading").element_children.last.text.squish).to eq("New user")
      expect(page.at_css("table a.thing-link[data-thing='#{user.id}']")["href"]).to eq(users_path(user: user.id))
      expect(page.css("table button")).to be_empty

      expect(body(users_path(user: user.id)).at_css("#thing-panel h2").text.squish).to eq("Demo Dispatcher Ozolina")
    end

    it "offers Make inactive in place of Delete for a user with calls, and makes the user inactive", :aggregate_failures do
      create(:alarm_call, registered_by: user)

      expect(bar(body(users_path(user: user.id)))).to eq([ "Edit", "Make inactive" ])
      patch user_path(user), params: { user: { active: "0" } }
      expect(user.reload.active?).to be(false)
      expect(bar(body(users_path(user: user.id)))).to eq([ "Edit" ])
    end

    it "asks before it deletes a user without calls, and offers no far end for the signed-in user", :aggregate_failures do
      page = body(users_path(user: user.id, ask: "delete"))
      expect(page.at_css("#thing-panel .panel-ask").text.squish).to start_with("Delete the user Demo Dispatcher Ozolina?")
      expect(bar(page)).to eq([ "Keep the user", "Delete the user" ])

      expect(bar(body(users_path(user: administrator.id)))).to eq([ "Edit" ])
    end

    it "says the rule at a wrong e-mail address, puts the focus in it and saves nothing", :aggregate_failures do
      patch user_path(user), params: { user: { email_address: "not an address" } }

      field = response.parsed_body.at_css("#user_email_address")
      expect([ response.status, field["aria-invalid"], field["autofocus"] ]).to eq([ 422, "true", "autofocus" ])
      expect(bar(response.parsed_body)).to eq([ "Save user", "Cancel" ])
    end
  end
end
