require "rails_helper"

RSpec.describe "The crew (CRW-01 … CRW-03, DYN-15)" do
  include_context "without the seeded records"

  let(:car) { create(:patrol_car, call_sign: "P-12") }
  let(:crew) { create(:user, :crew, patrol_car: car) }
  let(:dispatcher) { create(:user) }
  let(:site) do
    create(:guarded_site, name: "Demo Office 1", keyholder_phone: "+37100000011", access_notes: "Key at the reception",
                          address: create(:address, full_address: "Jēkaba iela 11, Rīga, LV-1050"))
  end
  let(:call) { create(:alarm_call, guarded_site: site, priority: :critical, alarm_type: :panic, sensor_zone: 2) }

  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
  end

  def page = response.parsed_body

  def dispatched = call.tap { CallStep.new(call, dispatcher).dispatch(car) }

  # HND-03: a call of a partner by occurrence, with every field of its site its rules may give.
  def taken_from_partner
    site = { "address_text" => "Tērbatas iela 14, Rīga, LV-1011", "number" => "00014177", "name" => "Demo Shop 14",
             "contract_number" => "D-2026-014", "keyholder_phone" => "+37100000014", "access_notes" => "Key at the guard post" }
    Call.create!(type: "AlarmCall", origin: :partner, alarm_type: :intrusion, sensor_zone: 3, priority: :high,
                 latitude: 56.9561, longitude: 24.1235, site_copy: site).tap do |taken|
      create(:handover, call: taken, partner: create(:partner, :ready, name: "Demo Security One", accepts_calls: true),
                        direction: :received)
    end
  end

  describe "the crew screen (CRW-01)" do
    before { sign_in_as(crew) }

    it "opens in place of the board" do
      get root_path

      expect(response).to redirect_to(crew_path)
    end

    it "shows the car's call with what the crew needs on the way", :aggregate_failures do
      dispatched
      get crew_path

      screen = page.at_css(".crew-call")
      expect(page.at_css(".crew-car").text.squish).to eq("P-12 Dispatched")
      expect(page.at_css(".crew [role=status]").text.squish).to eq("Call for P-12: Demo Office 1, critical, dispatched")
      expect(screen.text.squish).to include("Critical", "Demo Office 1", "Jēkaba iela 11, Rīga, LV-1050", "since the call",
                                            site.contract_number, "Alarm: panic", "Zone 2", "Key at the reception",
                                            "P-12 sent")
      expect(screen.at_css("a[href='tel:+37100000011']").text).to eq("+37100000011")
      # #177: the step stands in the bar at the bottom of the phone, named short.
      expect(page.css(".crew-bar [data-step]").map { |step| step.text.squish }).to eq([ "Accept" ])
      expect(page.at_css("form[action='#{call_acceptance_path(call)}']")).to be_present
      expect(page.at_css(".crew-actions").text)
        .to include("While notices are on, a reminder sounds every minute until you accept, up to 5 times.")
      expect(page.at_css("a[href='#{new_call_closing_path(call)}']")).to be_nil
      expect(page.at_css(".map-small [data-map-target=site]")[:id]).to eq("map_guarded_site_#{site.id}")
    end

    # HND-06, BR-27: the crew of the contractor sees the partner's site as
    # the partner's rules give it, in place of a site of ours.
    it "shows a call taken from a partner with what the partner gave of its site", :aggregate_failures do
      taken = taken_from_partner
      CallStep.new(taken, dispatcher).dispatch(car)
      get crew_path

      screen = page.at_css(".crew-call")
      expect(page.at_css(".crew [role=status]").text.squish).to eq("Call for P-12: Demo Shop 14, high, dispatched")
      expect(screen.text.squish).to include("Demo Shop 14", "From Demo Security One, its site 00014177",
                                            "Tērbatas iela 14, Rīga, LV-1011", "D-2026-014", "Alarm: intrusion",
                                            "Zone 3", "Key at the guard post", "P-12 sent")
      expect(screen.at_css("a[href='tel:+37100000014']").text).to eq("+37100000014")
      marker = page.at_css(".map-small [data-map-target=site]")
      expect([ marker[:id], marker["data-number"], marker["data-kind"] ]).to eq([ "map_alarm_call_#{taken.id}", "00014177", nil ])
    end

    # #287: a site the partner gave no name is named by its address, once.
    it "names a partner's site without a name by its address once", :aggregate_failures do
      taken = taken_from_partner
      taken.update_columns(site_copy: { "address_text" => "Tērbatas iela 14, Rīga, LV-1011" })
      CallStep.new(taken, dispatcher).dispatch(car)
      get crew_path

      screen = page.at_css(".crew-call").text.squish
      expect(screen.scan("Tērbatas iela 14, Rīga, LV-1011").size).to eq(1)
      expect(page.at_css(".map-small [data-map-target=site]")["data-number"]).to eq("Tērbatas iela 14")
    end

    # #293: an alarm call without a zone says its kind alone, for a site of
    # ours and for a partner's.
    it "shows the kind of an alarm call without a zone with no comma after it", :aggregate_failures do
      dispatched.update_columns(sensor_zone: nil)
      get crew_path
      expect(page.at_css(".crew-call p.secondary").text.squish).to eq("#{site.contract_number} · Alarm: panic")

      CallStep.new(call.reload, dispatcher).cancel("Test")
      taken = taken_from_partner
      taken.update_columns(sensor_zone: nil)
      CallStep.new(taken, dispatcher).dispatch(car)
      get crew_path
      expect(page.at_css(".crew-call p.secondary").text.squish).to eq("D-2026-014 · Alarm: intrusion")
    end

    it "says when the reminders have stopped (CRW-06)", :aggregate_failures do
      travel_to(6.minutes.ago) { dispatched }
      get crew_path

      # #177: the step stands in the bar at the bottom of the phone, named short.
      expect(page.css(".crew-bar [data-step]").map { |step| step.text.squish }).to eq([ "Accept" ])
      expect(page.at_css(".crew-actions").text.squish)
        .to include("The reminders have stopped; the dispatcher sees the call unanswered.")
    end

    it "offers Arrived once the call is accepted (CRW-01)", :aggregate_failures do
      CallStep.new(dispatched, dispatcher).accept
      get crew_path

      # #177: the step stands in the bar at the bottom of the phone.
      expect(page.css(".crew-bar [data-step]").map { |step| step.text.squish }).to eq([ "Arrived" ])
      expect(page.at_css(".crew-car").text.squish).to eq("P-12 Dispatched")
      expect(page.at_css(".crew-call").text.squish).to include("P-12 accepted")
    end

    it "offers the route to the site and records the phone's place at Arrived (CRW-07, CRW-08)", :aggregate_failures do
      CallStep.new(dispatched, dispatcher).accept
      get crew_path

      address = site.address
      # #177: Navigate stands on the map.
      expect(page.at_css(".crew-map a.route")["href"])
        .to eq("https://www.google.com/maps/dir/?api=1&destination=#{address.latitude},#{address.longitude}&travelmode=driving")
      form = page.at_css("form[action='#{call_arrival_path(call)}']")
      expect(form["data-controller"]).to eq("position")
      expect(form["data-action"]).to eq("submit->position#locate turbo:submit-end->position#reset")
      expect(form.css("input[type=hidden][data-position-target]").map { |input| input["name"] })
        .to eq(%w[ latitude longitude accuracy ])
      expect(page.at_css(".crew-actions").text).to include("Arrived and Close record where this phone is.")
    end

    it "records the phone's place at Close too (CRW-07)" do
      CallStep.new(dispatched, dispatcher).arrive
      get new_call_closing_path(call), headers: { "Turbo-Frame" => "modal" }

      expect(page.css("form[data-controller=position] input[type=hidden][data-position-target]").map { |input| input["name"] })
        .to eq(%w[ latitude longitude accuracy ])
    end

    it "offers Close once the car is on site", :aggregate_failures do
      # #178: the crew closes, as before the setting of who closes.
      Setting.current.update!(closer: "crew")
      CallStep.new(dispatched, dispatcher).arrive
      get crew_path

      expect(page.at_css("a[href='#{new_call_closing_path(call)}']")["data-turbo-frame"]).to eq("modal")
      expect(page.at_css("form[action='#{call_arrival_path(call)}']")).to be_nil
    end

    it "says when the car has no call", :aggregate_failures do
      get crew_path

      expect(page.at_css(".crew-idle").text.squish)
        .to include("No call for P-12", "and as a notice on this phone when notices are on")
      expect(page.at_css(".crew [role=status]").text.squish).to eq("No call for P-12")
    end

    it "shows on its map only its own call, without links to pages the crew may not open", :aggregate_failures do
      dispatched
      # More urgent on the board than the crew's own: as urgent, and older.
      other = create(:client_call, guarded_site: site, priority: :critical, caller_name: "Other Caller",
                                   received_at: 10.minutes.ago)
      CallStep.new(other, dispatcher).dispatch(create(:patrol_car))
      get crew_path

      marker = page.at_css(".map-small [data-map-target=site]")
      expect(marker["data-priority"]).to eq("critical")
      expect(marker.text).not_to include("Other Caller")
      expect(marker.css("a").map { |link| link[:href] }).to eq([])
    end

    it "lets the crew sign out" do
      delete session_path

      expect(response).to redirect_to(new_session_path)
    end

    it "follows every change of the car's call without a reload (DYN-15)", :aggregate_failures do
      get crew_path

      expect(page.at_css("turbo-cable-stream-source")["signed-stream-name"])
        .to eq(Turbo::StreamsChannel.signed_stream_name(:board))
      expect(page.at_css("meta[name=turbo-refresh-method]")[:content]).to eq("morph")
    end

    it "asks for its state when it comes back into view, after the changes it missed (DYN-15)", :aggregate_failures do
      get crew_path

      screen = page.at_css(".crew")
      expect(screen["data-controller"].split).to include("revisit")
      # A step still waiting for the server is let finish first; without the
      # network the screen keeps what it shows and tries again when it is back.
      expect(screen["data-action"].split).to include("visibilitychange@document->revisit#refresh",
                                                     "turbo:submit-start@document->revisit#start",
                                                     "turbo:submit-end@document->revisit#finish",
                                                     "online@window->revisit#retry")
      expect(JSON.parse(page.at_css("script[type=importmap]").text)["imports"]).to have_key("controllers/revisit_controller")
    end

    it "has the notice switch, kept through every refresh (CRW-04, CRW-05, DYN-16)", :aggregate_failures do
      get crew_path

      switch = page.at_css("#crew-notices[data-controller=notices]")
      expect(switch.key?("data-turbo-permanent")).to be(true)
      expect(switch["data-notices-key-value"]).to eq(CrewNotice.keys[:public_key])
      expect(switch["data-notices-url-value"]).to eq(push_subscription_path)
      expect(switch["data-notices-worker-value"]).to eq(pwa_service_worker_path(format: :js))
      expect(switch.css("[data-notices-target=state]").to_h { |state| [ state["data-state"], state.text.squish ] }).to eq(
        "on" => "Notices are on for this phone", "off" => "Notices are off for this phone",
        "blocked" => "Notices are blocked on this phone; allow them in the phone's settings",
        "unavailable" => "This browser cannot show notices. On an iPhone, add the application to the Home Screen " \
                         "and open it from there")
      expect(switch.css("button").map { |button| [ button.text.squish, button["data-action"] ] })
        .to eq([ [ "Turn on notices", "notices#turnOn" ], [ "Turn off notices", "notices#turnOff" ] ])
      expect(switch.css("[data-notices-target], button").map { |part| part.key?("hidden") }).to all(be(true))
    end

    it "works without the notice switch while the server's keys are missing in production", :aggregate_failures do
      allow(Rails.env).to receive(:production?).and_return(true)

      get crew_path

      expect(response).to have_http_status(:ok)
      expect(page.at_css(".crew-idle")).to be_present
      expect(page.at_css("#crew-notices")).to be_nil
    end

    it "opens its one screen from the system's name: no sections, no Menu button, no API key", :aggregate_failures do
      get crew_path

      expect(page.css("header nav, header button[popovertarget='main-menu']")).to be_empty
      # USR-09, USR-10: after the system's name come the theme, the language and the account button, nothing else.
      expect(page.at_css("header a.brand[href='#{root_path}'] + button[popovertarget='theme-menu']")).to be_present
      expect(page.css("header .header-bar > button").map { |button| button["popovertarget"] }).to eq(%w[ theme-menu language-menu account-menu ])
      expect(page.at_css("header a.brand")["aria-current"]).to eq("page")
      expect(page.at_css("header a[href='#{api_key_path}']")).to be_nil
    end

    it "gives the crew the account menu with its name, its role and Sign out", :aggregate_failures do
      get crew_path

      expect(page.at_css("header button[popovertarget='account-menu']").text.squish).to eq("DC Account, Demo Crew")
      menu = page.at_css("header #account-menu[popover]")
      expect(menu.text.squish).to eq("DC Demo Crew Crew Profile Sign out")
      expect(menu.at_css("form[action='#{session_path}'] input[name='_method']")[:value]).to eq("delete")
    end
  end

  describe "the crew's steps (CRW-02)" do
    before { sign_in_as(crew) }

    it "accepts its car's call and returns to its screen", :aggregate_failures do
      post call_acceptance_path(dispatched)

      expect(response).to redirect_to(crew_path)
      expect(flash[:notice]).to eq("Call accepted by P-12")
      expect(call.reload).to be_accepted
    end

    it "may not accept another car's call", :aggregate_failures do
      other = create(:alarm_call, guarded_site: site)
      CallStep.new(other, dispatcher).dispatch(create(:patrol_car))

      post call_acceptance_path(other)

      expect(flash[:alert]).to eq("Not allowed for your role")
      expect(other.reload).to be_dispatched
    end

    it "records the arrival of its car and returns to its screen", :aggregate_failures do
      post call_arrival_path(dispatched)

      expect(response).to redirect_to(crew_path)
      expect([ call.reload.status, car.reload.status ]).to eq(%w[ on_scene on_scene ])
    end

    it "shows the crew how far from the site it marked Arrived, as the dispatcher sees it (CRW-09)" do
      post call_arrival_path(dispatched), params: { latitude: "56.9712", longitude: "24.104642", accuracy: "12" }
      get crew_path

      expect(page.at_css(".arrival").text.squish).to eq("P-12 marked Arrived 2.2 km from the site · accuracy 12 m")
    end

    it "keeps where its phone was at the arrival, or that it is unknown (CRW-07)", :aggregate_failures do
      post call_arrival_path(dispatched), params: { latitude: "56.9522", longitude: "24.104642", accuracy: "12" }
      expect(call.step_positions.sole).to have_attributes(step: "arrival", user: crew, distance: 111)

      other = create(:alarm_call, guarded_site: site)
      CallStep.new(call.reload, dispatcher).close("other", "")
      CallStep.new(other, dispatcher).dispatch(car)
      post call_arrival_path(other)
      expect(other.step_positions.sole).to have_attributes(latitude: nil, distance: nil)
    end

    it "closes its car's call with an outcome", :aggregate_failures do
      # #178: the crew closes, as before the setting of who closes.
      Setting.current.update!(closer: "crew")
      CallStep.new(dispatched, dispatcher).arrive
      post call_closing_path(call), params: { outcome: "false_alarm", note: "Window closed" }

      expect(response).to redirect_to(crew_path)
      expect([ call.reload.status, call.outcome, car.reload.status ]).to eq(%w[ closed false_alarm available ])
    end
  end

  describe "the crew outside its screen (CRW-03)" do
    before { sign_in_as(crew) }

    it "leads every other page to the crew screen", :aggregate_failures do
      [ calls_path, guarded_sites_path, patrol_cars_path, statistics_path, users_path, api_key_path,
        addresses_path(q: "Jēkaba"), call_path(call), new_call_path, edit_call_path(call), map_path,
        new_call_cleanup_path ].each do |path|
        get path
        expect(response).to redirect_to(crew_path)
      end
    end

    it "refuses the steps of another car's call and leaves it as it was", :aggregate_failures do
      other = create(:alarm_call, guarded_site: site)
      CallStep.new(other, dispatcher).dispatch(create(:patrol_car))

      post call_arrival_path(other)
      expect(flash[:alert]).to eq("Not allowed for your role")
      expect(other.reload.status).to eq("dispatched")
    end

    it "opens no closing dialog for another car's call", :aggregate_failures do
      other = create(:alarm_call, guarded_site: site)
      CallStep.new(other, dispatcher).dispatch(create(:patrol_car))

      get new_call_closing_path(other), headers: { "Turbo-Frame" => "modal" }

      expect([ response, flash[:alert] ]).to match([ redirect_to(crew_path), "Not allowed for your role" ])
      expect(response.body).not_to include("Close the call")
    end

    it "refuses to cancel its own car's call, with the reason", :aggregate_failures do
      post call_cancellation_path(dispatched), params: { reason: "Test" }

      expect([ response, flash[:alert] ]).to match([ redirect_to(crew_path), "Not allowed for your role" ])
      expect(call.reload.status).to eq("dispatched")
    end

    it "refuses to dispatch a free car, with the reason", :aggregate_failures do
      post call_dispatch_path(call), params: { patrol_car_id: create(:patrol_car).id }

      expect(flash[:alert]).to eq("Not allowed for your role")
      expect(call.reload.status).to eq("pending")
    end
  end

  describe "the crew through the API (CRW-03)" do
    it "keeps where its phone was at the arrival (CRW-07)" do
      api_send(:post, api_v1_call_arrival_path(dispatched), user: crew, body: { latitude: 56.9522, longitude: 24.104642, accuracy: 12 })

      expect(call.step_positions.sole).to have_attributes(user: crew, distance: 111)
    end

    it "may not accept another car's call", :aggregate_failures do
      other = create(:alarm_call, guarded_site: site)
      CallStep.new(other, dispatcher).dispatch(create(:patrol_car))

      api_send(:post, api_v1_call_accept_path(other), user: crew)

      expect([ response.status, other.reload.status ]).to eq([ 403, "dispatched" ])
    end

    it "may accept its own car's call, record its arrival and closing, and nothing else", :aggregate_failures do
      # #178: the crew closes, as before the setting of who closes.
      Setting.current.update!(closer: "crew")
      expect(api_send(:post, api_v1_call_accept_path(dispatched), user: crew)).to include("status" => "accepted")
      expect(api_send(:post, api_v1_call_arrival_path(call), user: crew)).to include("status" => "on_scene")
      expect(api_send(:post, api_v1_call_close_path(call), user: crew, body: { outcome: "other" }))
        .to include("status" => "closed")

      other = create(:alarm_call, guarded_site: site)
      CallStep.new(other, dispatcher).dispatch(create(:patrol_car))
      api_send(:post, api_v1_call_arrival_path(other), user: crew)
      expect(response).to have_http_status(:forbidden)

      api_send(:get, api_v1_calls_path, user: crew)
      expect(response).to have_http_status(:forbidden)
      api_send(:get, api_v1_addresses_path(q: "Jēkaba"), user: crew)
      expect(response).to have_http_status(:forbidden)
      api_send(:post, api_v1_call_cancel_path(call), user: crew, body: { reason: "Test" })
      expect(response).to have_http_status(:forbidden)
    end
  end
end
