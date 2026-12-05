require "rails_helper"

RSpec.describe "The main screen: the calls beside the map (DSP-03, DYN-01)" do
  include_context "without the seeded records"

  before do
    sign_in_as(create(:user))
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: false))
  end

  def page = response.parsed_body

  def row(call) = page.at_css("##{ActionView::RecordIdentifier.dom_id(call)}.call-row")

  def names(selector) = page.css("#{selector} .call-place").map { |place| place.text.squish }

  def site(name) = create(:guarded_site, name:)

  describe "the column of calls" do
    let(:dispatcher) { create(:user) }

    def sent(name, **facts)
      create(:alarm_call, guarded_site: site(name), **facts).tap { |call| CallStep.new(call, dispatcher).dispatch(create(:patrol_car)) }
    end

    it "starts with the call that waits for a car, before calls of a higher priority that have theirs", :aggregate_failures do
      sent("Demo Warehouse 9", priority: :critical)
      sent("Demo Office 11", priority: :high)
      sent("Demo Shop 6", priority: :normal)
      create(:alarm_call, guarded_site: site("Demo Office 5"), priority: :low)
      get root_path

      expect(page.css("#calls-column h2").map { |heading| heading.text.squish }).to eq([ "Waiting for a car: 1", "In progress: 3" ])
      expect(page.css("#calls-column .call-place").map { |place| place.text.squish })
        .to eq([ "Demo Office 5", "Demo Warehouse 9", "Demo Office 11", "Demo Shop 6" ])
      expect(names(".call-lead")).to eq([ "Demo Office 5" ])
      expect(names(".calls-in-progress")).to eq([ "Demo Warehouse 9", "Demo Office 11", "Demo Shop 6" ])
    end

    it "says in full what the first call that waits is, and offers to dispatch a car", :aggregate_failures do
      call = travel_to(2.minutes.ago) do
        create(:alarm_call, guarded_site: site("Demo Office 5"), alarm_type: :intrusion, sensor_zone: 3)
      end
      get root_path

      lead = page.at_css(".call-lead")
      expect(lead.text.squish).to include("Demo Office 5", "2 min", call.guarded_site.contract_number,
                                          call.guarded_site.address.full_address, "High. Alarm: intrusion Zone 3")
      button = lead.at_css("a[href='#{new_call_dispatch_path(call)}']")
      expect([ button.text.squish, button["data-turbo-frame"] ]).to eq(%w[ Dispatch modal ])
    end

    it "keeps every call that waits in the first block, critical before high, each with its Dispatch", :aggregate_failures do
      later = create(:alarm_call, guarded_site: site("Demo Office 5"), priority: :high)
      create(:alarm_call, guarded_site: site("Demo Warehouse 9"), priority: :critical)
      get root_path

      expect(page.css("#calls-column h2").map { |heading| heading.text.squish }).to eq([ "Waiting for a car: 2" ])
      expect([ names(".call-lead"), names(".calls-waiting") ]).to eq([ [ "Demo Warehouse 9" ], [ "Demo Office 5" ] ])
      expect(row(later).at_css(".call-row-state").text.squish).to eq("High. Alarm: intrusion. Waits 0 min")
      expect(row(later).at_css(".call-row-head a[href='#{new_call_dispatch_path(later)}']")["data-turbo-frame"]).to eq("modal")
      expect(row(later).css("a[href='#{new_call_dispatch_path(later)}']").size).to eq(1)
    end

    it "offers Register call once, whatever the calls are", :aggregate_failures do
      registers = -> { get(root_path) && page.css("a[href='#{new_call_path}']").map { |link| link.text.squish } }

      expect(registers.call).to eq([ "Register call" ])
      create(:alarm_call, guarded_site: site("Demo Office 5"))
      expect(registers.call).to eq([ "Register call" ])
      sent("Demo Shop 6")
      expect(registers.call).to eq([ "Register call" ])
      expect(page.css(".column-head a[href='#{new_call_path}']").size).to eq(1)
    end

    it "starts with no call waiting when every call has its car", :aggregate_failures do
      sent("Demo Shop 6")
      get root_path

      expect(page.css("#calls-column h2").map { |heading| heading.text.squish }).to eq([ "Waiting for a car: 0", "In progress: 1" ])
      expect([ page.css(".call-lead").size, page.at_css(".panel-empty") ]).to eq([ 0, nil ])
    end

    it "says when there are no active calls", :aggregate_failures do
      get root_path

      expect(page.css("#calls-column h2").map { |heading| heading.text.squish }).to eq([ "Waiting for a car: 0" ])
      expect(page.at_css("#calls-column .panel-empty").text).to eq("No active calls.")
    end

    it "is named for a screen reader by the one heading of the page", :aggregate_failures do
      get root_path

      expect(page.css("h1").map { |heading| heading.text.squish }).to eq([ "Active calls" ])
      expect(page.at_css("#calls-column")["aria-labelledby"]).to eq(page.at_css("h1")["id"])
    end

    it "keeps the facts and the actions of a row closed behind a button that names them", :aggregate_failures do
      call = sent("Demo Shop 6", alarm_type: :intrusion, sensor_zone: 3)
      get root_path

      button = row(call).at_css("h3 button.call-row-button")
      details = row(call).at_css("##{button['aria-controls']}")
      expect(button.to_h.values_at("type", "aria-expanded", "data-action")).to eq(%w[ button false board#fold ])
      expect(details.key?("hidden")).to be(true)
      expect(details.text.squish).to include("Alarm: intrusion Zone 3", call.guarded_site.contract_number,
                                             call.guarded_site.address.full_address, "Received #{I18n.l(call.received_at)} · 0 min")
      expect(details.css("a, button").map { |action| action.text.squish })
        .to eq([ "Show on map", "Accepted", "Arrived", "Send another car", "Edit", "Cancel" ])
    end

    it "opens a row that waits to its facts, without a second Dispatch", :aggregate_failures do
      create(:alarm_call, guarded_site: site("Demo Warehouse 9"), priority: :critical)
      call = create(:alarm_call, guarded_site: site("Demo Office 5"), priority: :high)
      get root_path

      expect(row(call).css(".call-row-details a, .call-row-details button").map { |action| action.text.squish })
        .to eq([ "Show on map", "Edit", "Cancel" ])
    end

    it "offers a call without its car Edit and Cancel beside Dispatch" do
      create(:alarm_call, guarded_site: site("Demo Office 5"))
      get root_path

      expect(page.css(".call-lead .row-actions a").map { |action| action.text.squish }).to eq(%w[ Dispatch Edit Cancel ])
    end

    it "writes what a user named as text, never as markup" do
      create(:alarm_call, guarded_site: site("<b>Demo</b> & Co"))
      sent("<i>Demo</i> Shop")
      get root_path

      expect(page.css("#calls-column .call-place").map { |place| place.text.squish }).to eq([ "<b>Demo</b> & Co", "<i>Demo</i> Shop" ])
    end
  end

  # #166: the first call that waits names the free car to send, and sends it
  # in one press.
  describe "the car offered to the call that waits" do
    let!(:call) do
      create(:alarm_call, guarded_site: create(:guarded_site, name: "Demo Office 5",
                                                              address: create(:address, latitude: 56.9496, longitude: 24.1052)))
    end
    let(:car) { create(:patrol_car, call_sign: "P-03", position_source: :traccar) }

    def lead = page.at_css(".call-lead")

    def offered = lead.at_css("form[action='#{call_dispatch_path(call)}']")

    it "names the nearest free car with its distance, sends it in one press, and opens the dialog for another", :aggregate_failures do
      create(:car_position, patrol_car: car, latitude: 56.9496, longitude: 24.1482)
      get root_path

      expect(lead.at_css(".call-offer").text.squish).to eq("Nearest free car: P-03, 2.6 km in a straight line")
      expect([ offered.at_css("button").text.squish, offered.at_css("input[name=patrol_car_id]")["value"], offered["data-turbo-frame"] ])
        .to eq([ "Dispatch P-03", car.id.to_s, "_top" ])
      expect(lead.at_css("a[href='#{new_call_dispatch_path(call)}']").then { |other| [ other.text.squish, other["data-turbo-frame"] ] })
        .to eq([ "Other car", "modal" ])
    end

    it "names a free car without a position without a distance" do
      car
      get root_path

      expect(lead.at_css(".call-offer").text.squish).to eq("Free car: P-03, its place is not known")
    end

    it "says that no car is free and offers only the dialog", :aggregate_failures do
      get root_path

      expect(lead.at_css(".call-offer").text.squish).to eq("No free cars.")
      expect(offered).to be_nil
      expect(lead.at_css("a[href='#{new_call_dispatch_path(call)}']").text.squish).to eq("Dispatch")
    end

    it "says what it says today, and keeps the call waiting, when the car was sent elsewhere meanwhile", :aggregate_failures do
      car
      get root_path
      form = offered
      CallStep.new(create(:alarm_call), create(:user)).dispatch(car)
      post form["action"], params: { patrol_car_id: form.at_css("input[name=patrol_car_id]")["value"] }

      expect(flash[:alert]).to eq("Car P-03 is not available")
      expect(call.reload).to be_pending
    end
  end

  # #199: a call that waits for a car longer than the administrator's minutes
  # is marked by words and a sign, and the browser moves it on as minutes pass.
  describe "a call that waits too long" do
    def card(call) = page.at_css("##{ActionView::RecordIdentifier.dom_id(call)}")

    def waited(minutes, name) = travel_to(minutes.minutes.ago - 1.second) { create(:alarm_call, guarded_site: site(name)) }

    def shown(call, level) = card(call).at_css(".wait-words .level-#{level}").text.squish

    it "gives a call that waits its level and the minutes that move it on, and none to a call that has its car",
       :aggregate_failures do
      travel_to(10.minutes.ago) do
        create(:alarm_call, guarded_site: site("Demo Shop 6")).tap { |sent| CallStep.new(sent, create(:user)).dispatch(create(:patrol_car)) }
      end
      call = waited(0, "Demo Office 5")
      get root_path

      expect(page.css(".calls-in-progress [data-wait-level]")).to be_empty

      expect(card(call).to_h.slice("data-wait-level", "data-warn-after", "data-overdue-after", "data-received-at"))
        .to eq("data-wait-level" => "none", "data-warn-after" => "1", "data-overdue-after" => "3",
               "data-received-at" => call.received_at.iso8601)
      expect(card(call)["data-waiting-target"]).to include("level")
    end

    it "says in the first call that waits how long is too long, by words and a sign", :aggregate_failures do
      warned = waited(2, "Demo Office 5")
      get root_path
      expect([ card(warned)["data-wait-level"], shown(warned, "warning") ]).to eq([ "warning", "Waits longer than 1 min" ])
      expect(card(warned).css(".wait-words .level-warning svg, .waiting .level-warning svg").size).to eq(2)
    end

    it "marks every other call that waits by its own level, in its row", :aggregate_failures do
      overdue = waited(4, "Demo Warehouse 9")
      warned = waited(2, "Demo Office 5")
      get root_path

      expect(names(".call-lead")).to eq([ "Demo Warehouse 9" ])
      expect([ card(overdue)["data-wait-level"], shown(overdue, "overdue") ]).to eq([ "overdue", "Overdue: waits longer than 3 min" ])
      expect([ card(warned)["data-wait-level"], shown(warned, "warning") ]).to eq([ "warning", "Waits longer than 1 min" ])
      expect(row(warned).at_css(".call-row-button .wait-words .level-warning svg")).to be_present
    end

    it "follows the minutes the administrator set" do
      Setting.current.update!(warn_minutes: 5, overdue_minutes: 10)
      call = waited(6, "Demo Office 5")
      get root_path

      expect([ card(call)["data-wait-level"], shown(call, "warning"), card(call)["data-overdue-after"] ])
        .to eq([ "warning", "Waits longer than 5 min", "10" ])
    end
  end

  describe "the rows of the calls in progress" do
    let(:call) { create(:alarm_call, guarded_site: site("Demo Shop 6"), priority: :high) }
    let(:car) { create(:patrol_car, call_sign: "P-12") }
    let(:start) { Time.zone.local(2026, 10, 2, 19, 30) }

    def state
      get root_path
      [ row(call).at_css(".call-row-state").text.squish, row(call).at_css(".call-row-warning, .call-row-alarm")&.text&.squish ]
    end

    def minutes_from = row(call).at_css(".call-row-state [data-waiting-target=minutes]")["data-received-at"]

    before do
      travel_to(start - 5.minutes) { call }
      travel_to(start) { CallStep.new(call, create(:user)).dispatch(car) }
    end

    it "say that the car was sent and has not accepted yet, with the minutes since, recounted in the browser (CRW-06)",
       :aggregate_failures do
      travel_to(start + 3.minutes) { expect(state).to eq([ "High. P-12 sent, not accepted yet, 3 min", nil ]) }
      expect(minutes_from).to eq(call.reload.dispatched_at.iso8601)
      expect(page.at_css("#calls-column")["data-controller"]).to eq("waiting")
    end

    it "warn when the crew has not accepted for 5 minutes (CRW-06)" do
      travel_to(start + 6.minutes) { expect(state).to eq([ "High. P-12 sent, not accepted, 6 min", "Reminders stopped" ]) }
    end

    it "say that the car is on the way, with the minutes since the acceptance (UPD-12)", :aggregate_failures do
      travel_to(start + 2.minutes) { CallStep.new(call.reload, create(:user)).accept }

      travel_to(start + 6.minutes) { expect(state).to eq([ "High. P-12 on the way, 4 min", nil ]) }
      expect(minutes_from).to eq(call.reload.accepted_at.iso8601)
    end

    context "with the car on site" do
      before { travel_to(start + 12.minutes) { CallStep.new(call.reload, create(:user)).arrive } }

      def later(&) = travel_to(start + 16.minutes, &)

      it "say so, with the minutes since the arrival", :aggregate_failures do
        later { expect(state).to eq([ "High. P-12 on site, 4 min", nil ]) }
        expect(minutes_from).to eq(call.reload.arrived_at.iso8601)
      end

      it "say that the phone gave no position (CRW-09)" do
        create(:step_position, call:, latitude: nil, longitude: nil, distance: nil)
        later { expect(state).to eq([ "High. P-12 on site, the phone gave no position, 4 min", nil ]) }
      end

      it "warn of an arrival far from the site (CRW-09)" do
        create(:step_position, call:, distance: 240)
        later do
          expect(state).to eq([ "High. P-12 on site, 4 min", "P-12 marked Arrived 240 m from the site · accuracy 12 m" ])
        end
      end
    end

    it "make the priority bold when it is critical, and name it in any case", :aggregate_failures do
      travel_to(start + 1.minute) { state }
      expect(row(call).at_css(".call-row-state strong")).to be_nil

      call.reload.update!(priority: :critical)
      travel_to(start + 1.minute) { state }
      expect(row(call).at_css(".call-row-state strong").text).to eq("Critical.")
    end
  end

  describe "a crew's SOS (BR-21)" do
    let(:car) { create(:patrol_car, call_sign: "P-12") }

    it "is the first of the calls that wait, with the crew, its place and whether it is acknowledged", :aggregate_failures do
      create(:alarm_call, guarded_site: site("Demo Warehouse 9"), priority: :critical, received_at: 10.minutes.ago)
      sos = create(:sos_call, raised_by: car)
      get root_path

      lead = page.at_css(".call-lead")
      expect(lead["id"]).to eq(ActionView::RecordIdentifier.dom_id(sos))
      expect(lead.text.squish).to include("SOS", "Crew of P-12", "Position accuracy 12 m", "Crew's SOS", "From P-12", "Not acknowledged")
    end

    it "says in its row that a further signal waits to be acknowledged, once its car is sent", :aggregate_failures do
      sos = create(:sos_call, raised_by: car)
      CallStep.new(sos, create(:user)).dispatch(create(:patrol_car, call_sign: "P-03"))
      get root_path
      expect(row(sos).at_css("h3").text.squish).to start_with("SOS Crew of P-12")
      expect(row(sos).at_css("h3 .sos-waits")).to be_nil

      SosCall.signal(car, {})
      get root_path
      expect(row(sos).at_css("h3 .sos-waits").text.squish).to eq("Not acknowledged")
    end
  end

  describe "the legend (DSP-05)" do
    it "opens by a button on the map and is closed by default", :aggregate_failures do
      get root_path

      button = page.at_css("button.legend-button")
      expect(button.to_h.values_at("type", "aria-expanded", "aria-controls", "data-action"))
        .to eq(%w[ button false legend-panel board#toggleLegend ])
      expect(button.text.squish).to eq("Legend")
      expect(page.at_css("#legend-panel .map-legend")).to be_present
      expect(page.at_css("html").key?("data-legend")).to be(false)
    end

    it "is drawn open for a user who left it open, by that choice alone", :aggregate_failures do
      cookies["board_legend"] = "open"
      cookies["board_callsPanel"] = "minimized"
      get root_path
      expect(page.at_css("html").to_h.slice("data-legend", "data-calls-panel")).to eq("data-legend" => "open")
      expect(page.at_css("button.legend-button")["aria-expanded"]).to eq("true")

      cookies["board_legend"] = "anything"
      get root_path
      expect(page.at_css("html").key?("data-legend")).to be(false)
    end

    it "is left out while there is no map to explain" do
      allow(MapBuild).to receive(:new).and_return(instance_double(MapBuild, current: nil, attempted_since?: true))
      get root_path

      expect(page.css(".legend-button, #legend-panel")).to be_empty
    end
  end

  it "has no panel of cars, no sheet and nothing to minimize", :aggregate_failures do
    create(:patrol_car)
    get root_path

    expect(page.css(".board-cars, #cars-panel, .sheet-bar, .panel-toggle")).to be_empty
  end

  # DYN-10: the card is marked by the server; the stylesheet moves it.
  it "marks a critical call that has just come in for its arrival, and no other card", :aggregate_failures do
    earlier = travel_to(2.minutes.ago) { create(:alarm_call, alarm_type: :fire) }
    panic = create(:alarm_call, alarm_type: :panic)
    low = create(:alarm_call, alarm_type: :power_failure)
    get root_path
    marks = ->(call) { response.parsed_body.at_css("##{ActionView::RecordIdentifier.dom_id(call)}")["class"].to_s.split }

    expect(marks.call(panic)).to include("critical", "fresh")
    expect(marks.call(earlier)).to include("critical")
    expect(marks.call(earlier)).not_to include("fresh")
    expect(marks.call(low)).not_to include("fresh")
  end

  # BR-21: a crew's SOS is a critical call, and comes in as one.
  it "marks a crew's SOS that has just come in for its arrival" do
    sos = create(:sos_call)
    get root_path

    expect(response.parsed_body.at_css("##{ActionView::RecordIdentifier.dom_id(sos)}")["class"].split)
      .to include("critical", "fresh", "sos")
  end

  it "fills the window only on the main screen", :aggregate_failures do
    get root_path
    expect(response.parsed_body.at_css("body")["class"]).to eq("main-screen")

    get calls_path
    expect(response.parsed_body.at_css("body")["class"]).to be_nil
  end

  it "joins the board to the map: a call's site and a marker name the same site", :aggregate_failures do
    site = create(:guarded_site)
    create(:alarm_call, guarded_site: site)
    get root_path

    page = response.parsed_body
    card = page.at_css(".call-lead")
    expect(page.at_css(".board")["data-controller"]).to eq("board")
    expect(page.at_css(".board")["data-action"]).to eq("map:picked@window->board#mark")
    expect(card.at_css("button.call-place").to_h.values_at("data-action", "data-board-site-param"))
      .to eq([ "board#show", card["data-site"] ])
    expect(page.at_css("[data-map-target=site]##{card['data-site']}")).to be_present
  end

  it "names the site as plain text while there is no map to show it on", :aggregate_failures do
    allow(MapBuild).to receive(:new).and_return(instance_double(MapBuild, current: nil, attempted_since?: true))
    create(:alarm_call, guarded_site: create(:guarded_site, name: "Office North"))
    get root_path

    expect(page.at_css(".call-lead span.call-place").text).to eq("Office North")
    expect(page.at_css("[data-action='board#show']")).to be_nil
  end

  it "puts each message in an element of its own, so a fresh message shows after a faded one (DSP-04)",
     :aggregate_failures do
    first, second = create_list(:alarm_call, 2, guarded_site: create(:guarded_site))

    messages = [ first, second ].map do |call|
      post call_cancellation_path(call), params: { reason: "Test" }
      follow_redirect!
      response.parsed_body.at_css("body > .flash")
    end

    expect(messages.map(&:text)).to eq([ "Call cancelled", "Call cancelled" ])
    expect(messages.map { |message| message["id"] }).to all(match(/\Aflash-\S+\z/))
    expect(messages.map { |message| message["id"] }.uniq.size).to eq(2)
  end

  describe "the state of arrival in an open row (DSP-03)" do
    let(:call) { create(:alarm_call, guarded_site: create(:guarded_site)) }
    let(:car) { create(:patrol_car, call_sign: "P-12") }

    def arrival
      get root_path
      line = response.parsed_body.at_css(".call-row-details .car-state .arrival")
      [ line["data-arrival"], line.text.squish ]
    end

    it "names the car sent and not accepted, with the minutes since, recounted in the browser (CRW-06)",
       :aggregate_failures do
      travel_to(Time.zone.local(2026, 10, 2, 19, 25)) { call }
      travel_to(Time.zone.local(2026, 10, 2, 19, 30)) { CallStep.new(call, create(:user)).dispatch(car) }

      travel_to(Time.zone.local(2026, 10, 2, 19, 33)) do
        expect(arrival).to eq([ "sent", "P-12 sent 19:30 · not accepted · 3 min" ])
      end
      expect(response.parsed_body.at_css(".call-row-details .arrival [data-waiting-target=minutes]")["data-received-at"])
        .to eq(call.reload.dispatched_at.iso8601)
    end

    it "says when the crew has not accepted for 5 minutes (CRW-06)" do
      travel_to(Time.zone.local(2026, 10, 2, 19, 30)) { CallStep.new(call, create(:user)).dispatch(car) }

      travel_to(Time.zone.local(2026, 10, 2, 19, 36)) do
        expect(arrival).to eq([ "unanswered", "P-12 has not accepted for 6 min · reminders stopped" ])
      end
    end

    it "names the car on the way once accepted, with the minutes since the acceptance (UPD-12)", :aggregate_failures do
      travel_to(Time.zone.local(2026, 10, 2, 19, 30)) { CallStep.new(call, create(:user)).dispatch(car) }
      travel_to(Time.zone.local(2026, 10, 2, 19, 32)) { CallStep.new(call.reload, create(:user)).accept }

      travel_to(Time.zone.local(2026, 10, 2, 19, 36)) do
        expect(arrival).to eq([ "on-the-way", "P-12 accepted 19:32 · on the way 4 min" ])
      end
      expect(response.parsed_body.at_css(".call-row-details .arrival [data-waiting-target=minutes]")["data-received-at"])
        .to eq(call.reload.accepted_at.iso8601)
    end

    it "names the car on site and its time of arrival, recorded by radio" do
      travel_to(Time.zone.local(2026, 10, 2, 19, 30)) { CallStep.new(call, create(:user)).dispatch(car) }
      travel_to(Time.zone.local(2026, 10, 2, 19, 42)) { CallStep.new(call.reload, create(:user)).arrive }

      expect(arrival).to eq([ "on-site", "P-12 on site since 19:42 · by radio, no position" ])
    end

    it "says how far from the site the crew marked Arrived, framed as a warning beyond 200 m (CRW-09)",
       :aggregate_failures do
      travel_to(Time.zone.local(2026, 10, 2, 19, 30)) { CallStep.new(call, create(:user)).dispatch(car) }
      travel_to(Time.zone.local(2026, 10, 2, 19, 42)) { CallStep.new(call.reload, create(:user)).arrive }
      position = create(:step_position, call:, distance: 40)
      expect(arrival).to eq([ "on-site", "P-12 on site since 19:42 · 40 m from the site" ])

      position.update!(distance: 1412)
      expect(arrival).to eq([ "far", "P-12 marked Arrived 1.4 km from the site · accuracy 12 m" ])

      position.update!(distance: 999, accuracy: nil)
      expect(arrival).to eq([ "far", "P-12 marked Arrived 999 m from the site" ])

      position.update!(distance: 1000)
      expect(arrival).to eq([ "far", "P-12 marked Arrived 1.0 km from the site" ])

      position.update!(distance: 1950)
      expect(arrival).to eq([ "far", "P-12 marked Arrived 2.0 km from the site" ])

      position.update!(latitude: nil, longitude: nil, distance: nil)
      expect(arrival).to eq([ "no-position", "P-12 on site since 19:42 · the phone gave no position" ])
    end
  end
end
