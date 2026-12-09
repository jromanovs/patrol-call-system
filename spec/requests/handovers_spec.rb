require "rails_helper"

RSpec.describe "Handovers on the board and the call (HND-01 ... HND-08)" do
  include_context "without the seeded records"

  let(:dispatcher) { create(:user, locale: "en") }
  let(:site) { create(:guarded_site, name: "Demo Shop 14", address: create(:address, full_address: "Tērbatas iela 14, Rīga, LV-1011")) }
  let(:call) { create(:alarm_call, guarded_site: site) }

  before do
    sign_in_as(dispatcher)
    allow(Webhook).to receive(:post).and_return(200)
  end

  def page = response.parsed_body

  it "offers the partners that may take the site, each saying why, and no other (HND-01, HND-02)", :aggregate_failures do
    listing = create(:partner, :ready, name: "Demo Security Two", cooperation: :site_list)
    create(:site_share, partner: listing, guarded_site: site)
    create(:partner, :ready, name: "Demo Security Three", cities: [ "Rīga" ])
    create(:partner, :ready, name: "Sample Guard Ltd", cities: [ "Liepāja" ])
    create(:partner, name: "Waiting Key Ltd")
    create(:partner, :ready, name: "Gone Ltd", active: false)
    taken = create(:partner, :ready, name: "Already Ltd")
    create(:handover, call:, partner: taken)

    get new_call_handover_path(call)
    choices = page.css(".partner-choice").map { |choice| choice.css(".choice-name, .choice-why").map { |part| part.text.squish } }

    expect(choices).to eq([ [ "Demo Security Three", "It takes sites in Rīga" ], [ "Demo Security Two", "The site is on its list" ] ])
  end

  it "says when no partner may take the site" do
    get new_call_handover_path(call)

    expect(page.at_css(".empty-list").text.squish).to eq("No partner may take this site: none has it on its list or takes sites in its city.")
  end

  it "hands the call over, and the board and the panel show the partner (HND-01)", :aggregate_failures do
    partner = create(:partner, :ready, name: "Demo Security Two")
    post call_handovers_path(call), params: { partner_id: partner.id }

    expect(flash[:notice]).to eq("Handed over to Demo Security Two")
    expect(call.handovers.sole).to have_attributes(partner:, status: "offered", direction: "sent")
    get calls_path(call: call.id)
    expect(page.css("#call-panel .handovers li").map { |line| line.text.squish })
      .to eq([ "Demo Security Two: offered #{I18n.l(call.handovers.sole.offered_at, format: '%H:%M')} Withdraw" ])
  end

  it "offers Hand over to a partner on the board for a waiting call while a partner may take it" do
    create(:partner, :ready)
    call
    get root_path

    expect(page.at_css(".call-lead a[href='#{new_call_handover_path(call)}']").text.squish).to eq("Hand over to a partner")
  end

  it "names the partner in place of the car on the board while a call without a car follows its handover (BR-31)" do
    handover = create(:handover, call:, partner: create(:partner, name: "Demo Security Two"), status: :accepted,
                                 dispatched_at: 3.minutes.ago)
    call.update_columns(status: Call.statuses[:dispatched], dispatched_at: handover.dispatched_at)
    get root_path

    expect(page.at_css(".call-row .call-row-state").text.squish).to include("Demo Security Two")
  end

  describe "the call-out of the partner (HND-06, HND-12, HND-15)" do
    let(:partner) { create(:partner, name: "Demo Security Two", accept_minutes: 5) }

    it "shows the steps of the partner as those of an own car, and offers its outcome to close the call", :aggregate_failures do
      create(:handover, call:, partner:, sent_by: dispatcher, status: :completed, offered_at: 20.minutes.ago,
                        accepted_at: 19.minutes.ago, dispatched_at: 18.minutes.ago, crew_accepted_at: 17.minutes.ago,
                        arrived_at: 9.minutes.ago, completed_at: 2.minutes.ago, call_sign: "B-4",
                        arrival_position: { "latitude" => 56.9562, "longitude" => 24.1236, "accuracy" => 8, "distance" => 12 },
                        contractor_outcome: :intrusion_confirmed, contractor_note: "Back door forced")
      call.update_columns(status: Call.statuses[:on_scene], received_at: 21.minutes.ago, dispatched_at: 18.minutes.ago,
                          accepted_at: 17.minutes.ago,
                          arrived_at: 9.minutes.ago, reported_at: 2.minutes.ago, reported_note: "Back door forced",
                          reported_outcome: Call.outcomes[:intrusion_confirmed])
      get calls_path(call: call.id)
      panel = page.at_css("#call-panel")

      expect(panel.css("ol.call-steps .step-words").map { |words| words.text.squish }.drop(1))
        .to eq([ "Handed over to Demo Security Two by Demo Dispatcher", "Accepted by Demo Security Two", "Demo Security Two sent B-4",
                 "Accepted by the crew of B-4", "Arrived, 12 m from the site", "Closed by Demo Security Two: Intrusion confirmed" ])
      expect(panel.css(".call-panel-actions button").map { |action| action.text.squish }).to include("Close: Intrusion confirmed")
    end

    it "warns at the call when a period of the partner has passed, and changes nothing (BR-30)", :aggregate_failures do
      create(:handover, call:, partner:, offered_at: 6.minutes.ago)
      get root_path

      expect(page.css("##{ActionView::RecordIdentifier.dom_id(call)} .handover-overdue").map { |warning| warning.text.squish })
        .to eq([ "Not accepted in 5 min" ])
      expect(call.reload.status).to eq("pending")
    end

    it "suggests the result of an ended handover for us, beside what the partner says, and keeps the one chosen",
       :aggregate_failures do
      handover = create(:handover, call:, partner:, status: :withdrawn, ended_at: 1.minute.ago, partner_result: :not_made)
      get calls_path(call: call.id)
      result = page.at_css("#call-panel .handover-result")

      expect(result.at_css("select option[selected]").text).to eq("Not made")
      expect(result.at_css(".partner-result").text.squish).to eq("Partner says: Not made")
      patch call_handover_result_path(call, handover), params: { result: "recalled" }
      expect(handover.reload.result).to eq("recalled")
    end

    it "says in the panel of the call why its close is refused, where the panel takes the whole window (HND-11, #179)" do
      principal = create(:partner, name: "Demo Security One", their_rules: { "requires_photo" => true })
      taken = create(:alarm_call, guarded_site: site, status: :on_scene, patrol_car: create(:patrol_car), dispatched_at: 9.minutes.ago,
                                  arrived_at: 2.minutes.ago)
      create(:handover, call: taken, partner: principal, direction: :received, status: :on_scene)
      post call_closing_path(taken), params: { outcome: "false_alarm" }, headers: { "HTTP_REFERER" => calls_path(call: taken.id) }
      follow_redirect!

      expect(page.at_css("#call-panel .panel-flash").text.squish).to eq("Demo Security One requires a photo")
    end

    it "gives the handovers of a call in the API (API-02)" do
      handover = create(:handover, call:, partner:, offered_at: Time.zone.parse("2026-12-08 11:20"), result: :carried_out)
      body = api_get(api_v1_call_path(call), user: dispatcher)

      expect(body["handovers"]).to eq([ { "number" => handover.number, "partner" => "Demo Security Two", "direction" => "sent",
                                         "status" => "offered", "offered_at" => handover.offered_at.iso8601, "accepted_at" => nil,
                                         "dispatched_at" => nil, "crew_accepted_at" => nil, "arrived_at" => nil,
                                         "completed_at" => nil, "ended_at" => nil, "result" => "carried_out",
                                         "partner_result" => nil } ])
    end
  end

  it "hands over a call that has its own car, from its row on the board and from its panel (HND-02, BR-26)", :aggregate_failures do
    create(:partner, :ready, name: "Demo Security Two", cities: [ "Rīga" ])
    call.update!(status: :dispatched, dispatched_at: 2.minutes.ago, patrol_car: create(:patrol_car, call_sign: "P-03"))

    get root_path
    expect(page.css("##{ActionView::RecordIdentifier.dom_id(call)} .row-actions a").map { |link| link.text.squish })
      .to include("Hand over to a partner")
    get calls_path(call: call.id)
    expect(page.css("#call-panel .call-panel-actions a").map { |link| link.text.squish }).to include("Hand over to a partner")
  end

  it "shows the handover of a call in its row on the board, with Withdraw (HND-07)" do
    create(:handover, call:, partner: create(:partner, name: "Demo Security Two"), offered_at: Time.zone.parse("2026-12-08 11:20"))
    get root_path
    lines = page.css("##{ActionView::RecordIdentifier.dom_id(call)} .handovers li").map { |line| line.text.squish }

    expect(lines).to eq([ "Demo Security Two: offered 11:20 Withdraw" ])
  end

  describe "a call that follows its handover (BR-31)" do
    let(:handover) do
      create(:handover, call:, partner: create(:partner, name: "Demo Security Two"), status: :accepted, offered_at: 5.minutes.ago,
                        accepted_at: 4.minutes.ago, dispatched_at: 3.minutes.ago)
    end

    before do
      call.update_columns(status: Call.statuses[:dispatched], received_at: 6.minutes.ago, dispatched_at: handover.dispatched_at)
    end

    # BR-26: an own car is sent beside the partner's, as a further car.
    it "offers no step of an own car it has not, but an own car, and names the partner in its steps", :aggregate_failures do
      get calls_path(call: call.id)
      panel = page.at_css("#call-panel")

      expect(panel.css(".call-panel-actions a, .call-panel-actions button").map { |action| action.text.squish })
        .to eq([ "Own car", "Edit", "Cancel" ])
      expect(panel.css("ol.call-steps .step-words").map { |words| words.text.squish }.last).to eq("Demo Security Two sent a car")
      get root_path
      expect(page.css(".call-row .row-actions button").map { |action| action.text.squish }).not_to include("Accepted", "Arrived")
    end

    it "names the partner as its car, and stops no reminder of a crew of ours after their minutes", :aggregate_failures do
      call.update_columns(dispatched_at: (Call::REMINDERS + 2).minutes.ago)
      get calls_path(call: call.id)
      car = page.css("#call-panel dl.details > div").find { |row| row.at_css("dt").text.squish == "Car" }

      expect(car.at_css("dd").text.squish).to eq("Demo Security Two")
      expect(call.reload.arrival).to eq("sent")
      get root_path
      expect(page.css(".call-row-alarm")).to be_empty
    end

    it "is closed by the dispatcher once the partner's crew arrived" do
      handover.update!(status: :on_scene, arrived_at: 1.minute.ago)
      call.update_columns(status: Call.statuses[:on_scene], arrived_at: handover.arrived_at)
      post call_closing_path(call), params: { outcome: "false_alarm" }

      expect(call.reload.status).to eq("closed")
    end
  end

  it "withdraws a handover with a reason, and refuses it after the arrival (HND-07, HND-08)", :aggregate_failures do
    handover = create(:handover, call:, partner: create(:partner, :ready))
    post call_handover_withdrawal_path(call, handover), params: { reason: "Client called back" }
    expect([ handover.reload.status, handover.reason ]).to eq([ "withdrawn", "Client called back" ])

    late = create(:handover, call:, partner: create(:partner, :ready), status: :on_scene)
    post call_handover_withdrawal_path(call, late), params: { reason: "Too late" }
    expect(flash[:alert]).to eq("The crew is on site: the call-out cannot be withdrawn")
  end

  describe "a call taken from a partner (HND-03, HND-05)" do
    let(:principal) { create(:partner, :ready, name: "Demo Security One", accepts_calls: true) }
    let(:taken) do
      Call.create!(type: "AlarmCall", origin: :partner, alarm_type: :intrusion, priority: :high, latitude: 56.9561, longitude: 24.1235,
                   site_copy: { "address_text" => "Tērbatas iela 14, Rīga, LV-1011", "number" => "00014177", "name" => "Demo Shop 14" })
        .tap { |taken| create(:handover, call: taken, partner: principal, direction: :received) }
    end

    it "says on the board which partner it is from and the number of its site there, with Accept and Refuse", :aggregate_failures do
      taken
      get root_path
      lead = page.at_css(".call-lead")

      expect(lead.at_css(".call-from-partner").text.squish).to eq("From Demo Security One, its site 00014177")
      expect(lead.css(".handover-answer a, .handover-answer button").map { |action| action.text.squish }).to eq(%w[ Accept Refuse ])
    end

    # #296: the label of the row says the preposition, the partner follows it.
    it "names the partner and its site after the label of its row in the panel, in each language" do
      rows = %w[ en lv ru ].map do |locale|
        dispatcher.update!(locale:)
        get calls_path(call: taken.id)
        page.css("#call-panel dl > div").find { |row| row.text.include?("Demo Security One") }.text.squish
      end

      expect(rows).to eq([ "Came from Demo Security One, its site 00014177", "Pienāca no Demo Security One, tā objekts 00014177",
                           "Пришёл от Demo Security One, его объект 00014177" ])
    end

    # #278: a mark of its own at the partner's coordinates, told apart from
    # the sites of ours, with the way of the nearest free car of ours.
    it "marks the call on the map at the partner's coordinates, with the way of the nearest free car", :aggregate_failures do
      allow(MapBuild).to receive(:new)
        .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
      taken
      car = create(:patrol_car, call_sign: "P-03", position_source: :traccar)
      create(:car_position, patrol_car: car, latitude: 56.9400, longitude: 24.0700, recorded_at: 1.minute.ago)
      get root_path

      mark = page.at_css(".map-sites li#map_alarm_call_#{taken.id}")
      expect(mark.to_h.values_at("data-latitude", "data-longitude", "data-number", "data-origin", "data-sign"))
        .to eq(%w[ 56.9561 24.1235 00014177 partner waiting ])
      expect(mark["data-label"]).to eq("Demo Shop 14, high call from Demo Security One, waiting for a car")
      expect(page.at_css(".map-ways li")["data-to"]).to eq("[24.1235,56.9561]")
      # #293: a call without a zone says its kind alone.
      expect(mark.at_css(".map-popup > p").text.squish).to eq("Alarm: intrusion")
      expect(page.at_css("#legend-panel").text.squish)
        .to include("Dashed frame: a call from a partner, at the place it gave, named by its number of the site or by the street")
    end

    # #287: a site the partner gave no name is named by its address, once;
    # beside it the contract number, as for a site of ours.
    it "names a site without a name by its address once, with the contract number the rules give", :aggregate_failures do
      Call.create!(type: "AlarmCall", origin: :partner, alarm_type: :intrusion, latitude: 56.9561, longitude: 24.1235,
                   site_copy: { "address_text" => "Tērbatas iela 14, Rīga, LV-1011", "contract_number" => "D-2026-014" })
          .tap { |taken| create(:handover, call: taken, partner: principal, direction: :received) }
      get root_path
      lead = page.at_css(".call-lead").text.squish

      expect(lead.scan("Tērbatas iela 14, Rīga, LV-1011").size).to eq(1)
      expect(lead).to include("D-2026-014")
    end

    # BR-27: the reference of a site of the partner's list is for matching;
    # its people see the number only when the partner's rule gives it.
    it "names no number of a site of the partner's list that the partner's rule does not show" do
      listed = create(:partner_site, partner: principal, site_ref: "00014177", details: { "name" => "Demo Shop 14" })
      Call.create!(type: "AlarmCall", origin: :partner, alarm_type: :intrusion, partner_site: listed,
                   latitude: listed.latitude, longitude: listed.longitude)
          .tap { |taken| create(:handover, call: taken, partner: principal, direction: :received) }
      get root_path

      expect(page.at_css(".call-lead .call-from-partner").text.squish).to eq("From Demo Security One")
    end

    it "accepts, and refuses with a reason, which cancels the call", :aggregate_failures do
      post call_handover_acceptance_path(taken)
      expect(taken.handovers.sole.status).to eq("accepted")

      other = Call.create!(type: "AlarmCall", origin: :partner, alarm_type: :fire, latitude: 56.95, longitude: 24.12,
                           site_copy: { "address_text" => "Rīga" })
      create(:handover, call: other, partner: principal, direction: :received)
      post call_handover_refusal_path(other), params: { reason: "" }
      expect(flash[:alert]).to eq("Say why the call is refused")
      post call_handover_refusal_path(other), params: { reason: "No free car in Rīga" }
      expect([ other.reload.status, other.handovers.sole.status ]).to eq(%w[ cancelled rejected ])
    end
  end
end
