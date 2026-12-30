require "rails_helper"

# #179: the screen Calls with its view List, the panel of a call and the
# filter line shared with the view Summary (statistics_spec.rb).
RSpec.describe "Calls list" do
  include_context "without the seeded records"

  let(:site) { create(:guarded_site, name: "Warehouse No. 3", district: :north) }
  let(:car) { create(:patrol_car, call_sign: "P-12") }
  let(:dispatcher) { create(:user, name: "Night Dispatcher") }

  def now = Time.zone.local(2026, 12, 5, 19, 0)

  before do
    travel_to(now)
    sign_in_as(dispatcher)
  end

  def body(**params)
    get calls_path, params: params
    response.parsed_body
  end

  def received(at, *traits, **attributes) = create(:alarm_call, *traits, guarded_site: site, received_at: at, **attributes)

  def rows(page) = page.css("table.calls-table tbody tr.call-line")

  # A step at its minute after the call; the clock comes back to now after it.
  def step(call, minute)
    travel_to(call.received_at + minute.minutes)
    yield CallStep.new(call.reload, dispatcher)
    travel_to(now)
  end

  describe "pages of 25 rows with a heading for each day" do
    # One call as the factory makes it, the others copied from it in one statement.
    before do
      facts = received(now - 1.minute).reload.attributes.slice(*Call.column_names).except("id")
      Call.insert_all!((1..162).map { |index| facts.merge("received_at" => now - (index * 4).hours - 1.minute) })
    end

    it "shows 25 rows, the count with its dates and a pager", :aggregate_failures do
      page = body

      expect(rows(page).size).to eq(25)
      expect(page.at_css("p.count").text.squish).to eq("163 calls, 06.11.2026 to 05.12.2026")
      expect(page.at_css("nav.pager .pager-rows").text.squish).to eq("Rows 1 to 25 of 163")
      expect(page.css("nav.pager a").map(&:text)).to eq(%w[ 2 3 7 Next ])
      expect(page.at_css("nav.pager [aria-current=page]").text).to eq("1")
    end

    it "shows the last page with what is left, and Previous", :aggregate_failures do
      page = body(page: "7")

      expect(rows(page).size).to eq(13)
      expect(page.at_css("nav.pager .pager-rows").text.squish).to eq("Rows 151 to 163 of 163")
      expect(page.css("nav.pager a").first.text).to eq("Previous")
      expect(rows(body(page: "99")).size).to eq(13)
    end

    it "heads each day of the page with its name and its calls in the filter", :aggregate_failures do
      page = body
      headings = page.css("table.calls-table tbody th.day").map { |cell| cell.text.squish }

      expect(headings.first).to eq("Saturday 05.12.2026, 5 calls")
      expect(headings.second).to eq("Friday 04.12.2026, 6 calls")
      expect(page.at_css("table.calls-table tbody tr.call-line td.time").text.squish).to eq("18:59")
    end

    it "keeps the filter in the links of the pager" do
      link = body(status: "pending").at_css("nav.pager a")

      expect(Rack::Utils.parse_query(URI(link["href"]).query)).to eq("status" => "pending", "page" => "2")
    end
  end

  describe "the filter line" do
    let!(:call) { received(now - 2.hours, alarm_type: :fire, sensor_zone: 7) }

    it "applies a change at once and keeps it in the page address (DYN-06)", :aggregate_failures do
      page = body
      form = page.at_css("form.call-filter")

      expect(form["data-controller"]).to eq("auto-submit")
      expect(form["data-turbo-action"]).to eq("replace")
      expect(page.at_css("meta[name='turbo-refresh-method']")["content"]).to eq("morph")
      expect(form.at_css("input[type=search][name=q]")["data-action"]).to eq("input->auto-submit#submit")
      expect(form.css("input[type=radio], input[type=checkbox], input[type=date]").map { |field| field["data-action"] }.uniq)
        .to eq([ "change->auto-submit#submit" ])
      expect(form.css("input[type=submit], button[type=submit]")).to be_empty
    end

    it "offers the periods, the states and the five groups of Filters", :aggregate_failures do
      form = body.at_css("form.call-filter")

      expect(form.css("input[name=period]").map { |field| field["value"] }).to eq(%w[ today 7 30 chosen ])
      expect(form.at_css("input[name=period][checked]")["value"]).to eq("30")
      expect(form.css("input[name=status]").map { |field| field["value"] }).to eq([ "", "open", "closed", "cancelled" ])
      expect(form.css(".filter-sheet fieldset legend").map(&:text))
        .to eq([ "Priority", "Kind of call", "Came from", "District", "Outcome" ])
      expect(form.css(".filter-sheet input[name='origin[]'] + label").map(&:text))
        .to eq([ "Dispatcher", "Monitoring software", "Partner", "Crew" ])
      expect(form.at_css("button[popovertarget=filter-sheet]").text.squish).to eq("Filters")
    end

    it "shows each filter set as a tag that removes it, and one Clear filters", :aggregate_failures do
      page = body(district: %w[ north ], priority: %w[ critical high ], q: "ware")

      tags = page.css(".chosen a.tag").to_h { |tag| [ tag.text.squish, Rack::Utils.parse_nested_query(URI(tag["href"]).query) ] }
      expect(tags.keys).to eq([ "Search: ware", "Priority: Critical, High", "District: North" ])
      expect(tags["District: North"]).to eq("q" => "ware", "priority" => %w[ critical high ])
      expect(page.at_css(".chosen a.clear")["href"]).to eq(calls_path)
      expect(page.at_css("button[popovertarget=filter-sheet]").text.squish).to eq("Filters, 2 set")
    end

    it "finds the calls of all the chosen values of a group", :aggregate_failures do
      received(now - 3.hours, priority: :low)
      received(now - 4.hours, priority: :normal)

      expect(rows(body(priority: %w[ critical low ])).size).to eq(2)
      expect(rows(body(priority: "low")).size).to eq(1)
    end

    it "finds the calls by where they came from and tags the choice (FLT-01, BR-24)", :aggregate_failures do
      received(now - 3.hours, :from_system)
      received(now - 4.hours)

      page = body(origin: %w[ system ])
      expect(rows(page).size).to eq(1)
      expect(page.css(".chosen a.tag").map { |tag| tag.text.squish }).to eq([ "Came from: Monitoring software" ])
    end

    it "picks the open calls by the state Open, and still a status by its name (FLT-01)", :aggregate_failures do
      closed = received(now - 3.hours)
      step(closed, 1) { |steps| steps.cancel("Client called back") }

      expect(rows(body(status: "open")).map { |row| row.at_css("a.call-link")["data-call"] }).to eq([ call.id.to_s ])
      expect(rows(body(status: "cancelled")).map { |row| row.at_css("a.call-link")["data-call"] }).to eq([ closed.id.to_s ])
      expect(rows(body(status: "pending")).size).to eq(1)
    end

    it "takes today, 7 days and a chosen period of whole days in Riga time (FLT-02)", :aggregate_failures do
      received(Time.zone.local(2026, 12, 4, 23, 59))
      received(Time.zone.local(2026, 11, 28, 0, 0))

      expect(body(period: "today").at_css("p.count").text.squish).to eq("1 call, 05.12.2026")
      expect(body(period: "7").at_css("p.count").text.squish).to eq("2 calls, 29.11.2026 to 05.12.2026")
      page = body(from: "2026-11-28", to: "2026-11-28")
      expect(page.at_css("p.count").text.squish).to eq("1 call, 28.11.2026")
      expect(page.at_css("input[name=period][checked]")["value"]).to eq("chosen")
    end

    it "names a period whose start is after its end and leaves the period out (FLT-02)", :aggregate_failures do
      page = body(from: "2026-12-05", to: "2026-12-01")

      expect(page.at_css(".field-error").text).to eq("Period start is after period end")
      expect(page.at_css("p.count").text.squish).to eq("1 call")
    end

    it "asks for 2 characters and keeps the whole list for a shorter text (FLT-01)", :aggregate_failures do
      page = body(q: "w")

      expect(page.at_css(".field-error").text).to eq("Enter at least 2 characters")
      expect(rows(page).size).to eq(1)
    end

    it "says what was looked for when nothing matches and offers a wider period and Clear filters (FLT-03)",
       :aggregate_failures do
      page = body(q: "Kalnciema 999", period: "today")

      expect(page.at_css(".nothing-found h2").text).to eq("No calls match the filter")
      expect(page.at_css(".nothing-found p").text.squish).to eq('Looked for: Search: Kalnciema 999; Period: Today.')
      expect(page.css(".nothing-found a").to_h { |link| [ link.text, link["href"] ] })
        .to eq("Last 7 days" => calls_path(q: "Kalnciema 999", period: "7"), "Clear filters" => calls_path)
      expect(page.at_css("table.calls-table")).to be_nil
    end

    it "offers all the calls since the first as the period wider than 30 days" do
      received(Time.zone.local(2026, 6, 1, 8, 0))

      link = body(q: "nothing like it").at_css(".nothing-found a")
      expect([ link.text, link["href"] ]).to eq([ "Since 01.06.2026",
                                                  calls_path(q: "nothing like it", from: "2026-06-01", to: "2026-12-05") ])
    end

    it "gives every field of the filter a label and a hint (DSP-04)" do
      expect(fields_without_label_or_hint(body)).to be_empty
    end
  end

  describe "a row" do
    it "tells the time, the site with its number, the call, the priority, the state, the car, the outcome and the minutes",
       :aggregate_failures do
      call = received(now - 30.minutes, alarm_type: :fire, sensor_zone: 7)
      step(call, 5) { |steps| steps.dispatch(car) }
      step(call, 7, &:accept)
      step(call, 17, &:arrive)
      step(call, 30) { |steps| steps.close("false_alarm", "") }

      cells = rows(body).first.css("td").map { |cell| cell.text.squish }
      expect(cells).to eq([ "18:30", "#{site.number} Warehouse No. 3", "Alarm: fire, Zone 7", "Critical", "Closed",
                            "P-12", "False alarm", "30", "17.0" ])
    end

    it "puts a dash in an empty cell and counts the minutes of an open call in the browser (DYN-03)", :aggregate_failures do
      received(now - 25.minutes)

      page = body
      row = rows(page).first
      expect(row.css("td.car, td.outcome, td.to-arrival").map(&:text).map(&:squish)).to eq(%w[ - - - ])
      expect(row.at_css("td.handling [data-waiting-target=minutes]").text.squish).to eq("25")
      expect(page.at_css("table.calls-table")["data-controller"].split).to include("waiting")
    end

    it "marks an SOS, an arrival far from the site and an acceptance after the last reminder", :aggregate_failures do
      sos = create(:sos_call, raised_by: car, received_at: now - 10.minutes)
      late = received(now - 40.minutes)
      step(late, 1) { |steps| steps.dispatch(create(:patrol_car)) }
      step(late, 7, &:accept)
      far = received(now - 50.minutes)
      create(:step_position, call: far, distance: 240)

      marks = rows(body).to_h { |row| [ row.at_css("a.call-link")["data-call"].to_i, row ] }
      expect(marks[sos.id].at_css(".sos-label").text).to eq("SOS")
      expect(marks[late.id]["class"]).to include("marked")
      expect(marks[late.id].at_css(".call-mark").text.squish).to eq("Accepted after the reminders")
      expect(marks[far.id].at_css(".call-mark").text.squish).to eq("Arrived 240 m from the site")
    end

    # A crew's SOS names its crew already, as "Crew's SOS, From P-12".
    it "says under the call where it came from when neither a dispatcher nor a crew raised it (EXT-07)",
       :aggregate_failures do
      calls = { own: received(now - 10.minutes), system: received(now - 20.minutes, :from_system),
                partner: received(now - 30.minutes, registered_by: nil, origin: :partner),
                crew: create(:sos_call, raised_by: car, received_at: now - 40.minutes) }

      lines = rows(body).to_h { |row| [ row.at_css("a.call-link")["data-call"].to_i, row.at_css("td.call .call-from")&.text&.squish ] }
      expect(calls.transform_values { |call| lines.fetch(call.id) })
        .to eq(own: nil, system: "From monitoring software", partner: "From a partner", crew: nil)
    end

    it "opens the call in the panel by an address that names it and keeps the filter", :aggregate_failures do
      call = received(now - 30.minutes)

      link = rows(body(status: "open")).first.at_css("a.call-link")
      expect(link["href"]).to eq(calls_path(status: "open", call: call.id))
      expect(link["data-turbo-action"]).to eq("replace")
    end

    it "keeps the sort links with the filter; the first click on Time shows the oldest first (SRT-01)",
       :aggregate_failures do
      received(now - 30.minutes)

      links = body(status: "pending").css("table.calls-table th a").to_h do |link|
        [ link.text.squish, Rack::Utils.parse_query(URI(link["href"]).query) ]
      end
      expect(links["Time"]).to eq("status" => "pending", "sort" => "received_at", "direction" => "asc")
      expect(links.keys).to eq([ "Time", "Site", "Call", "Priority", "State", "Car", "Outcome", "Handling, min",
                                 "To arrival, min" ])
    end

    it "shows the day with the time, and no day headings, in another order than by time", :aggregate_failures do
      received(now - 30.minutes)

      page = body(sort: "priority")
      expect(page.at_css("th.day")).to be_nil
      expect(rows(page).first.at_css("td.time").text.squish).to eq("05.12.2026 18:30")
    end
  end

  describe "the panel of a call (DSP-02)" do
    let(:call) { received(Time.zone.local(2026, 12, 5, 9, 0), alarm_type: :fire, sensor_zone: 7) }

    # Read once, after the steps the example takes.
    let(:panel) { body(call: call.id).at_css("#call-panel") }

    def steps = panel.css("ol.call-steps li").map { |item| item.css("time, .step-words, .step-after").map { |part| part.text.squish } }

    def details = panel.css("dl.details div").to_h { |row| [ row.at_css("dt").text, row.at_css("dd").text.squish ] }

    it "stands beside the list and tells the site, the address, the call and its state", :aggregate_failures do
      page = body(call: call.id)

      expect(page.at_css("table.calls-table")).to be_present
      expect(page.at_css("#call-panel h2").text.squish).to eq("#{site.number} Warehouse No. 3")
      expect(page.at_css("#call-panel .call-panel-what").text.squish).to eq("Critical. Alarm: fire, Zone 7. Pending.")
      expect(page.at_css("#call-panel a.close-panel")["href"]).to eq(calls_path)
      expect(page.at_css("tr.call-line[aria-current=true] a.call-link")["data-call"]).to eq(call.id.to_s)
    end

    it "tells where the call came from, a dispatcher's call too, and names the system and its number of the alarm (EXT-07)",
       :aggregate_failures do
      expect(details).to include("Came from" => "Dispatcher")

      sent = received(now - 1.hour, :from_system, external_system: create(:external_system, name: "Demo Monitor"),
                                                  external_id: "A-2026-000417")
      get calls_path(call: sent.id)
      page = response.parsed_body
      expect(page.css("#call-panel dl.details div").to_h { |row| [ row.at_css("dt").text, row.at_css("dd").text.squish ] })
        .to include("Came from" => "Monitoring software: Demo Monitor, alarm A-2026-000417")
      expect(page.at_css("#call-panel ol.call-steps .step-words").text.squish).to eq("Received from monitoring software")
    end

    it "lists the steps with their times, who made each and how long after the call", :aggregate_failures do
      step(call, 5) { |steps| steps.dispatch(car) }
      step(call, 7, &:accept)
      step(call, 17, &:arrive)

      expect(steps).to eq([ [ "09:00", "Received, registered by #{call.registered_by.name}", "0 min" ],
                            [ "09:05", "P-12 sent by Night Dispatcher", "5 min" ],
                            [ "09:07", "Accepted by the crew of P-12", "7 min" ],
                            [ "09:17", "Arrived", "17 min" ] ])
      expect(details).to include("Received" => "05.12.2026 09:00", "Car" => "P-12", "Response time" => "17.0 min")
    end

    it "says that the setting sent the car of a call from an external system (EXT-06)" do
      sent = received(now - 1.hour, :from_system)
      travel_to(sent.received_at) { CallStep.new(sent, nil).dispatch(car) }
      travel_to(now)
      get calls_path(call: sent.id)

      expect(response.parsed_body.css("#call-panel ol.call-steps .step-words").map { |words| words.text.squish }.second)
        .to eq("P-12 sent automatically, by the setting of external systems")
    end

    it "tells where the crew's phone was at its steps, or that it is unknown (CRW-07)", :aggregate_failures do
      Setting.current.update!(closer: "crew")
      crew = create(:user, :crew, name: "Demo Crew", patrol_car: car)
      step(call, 5) { |steps| steps.dispatch(car) }
      CallStep.new(call.reload, crew).arrive(position: { latitude: "56.9522", longitude: "24.104642", accuracy: "12" })
      CallStep.new(call.reload, crew).close("other", "", position: {})

      expect(details["Arrival position"]).to eq("111 m from the site · accuracy 12 m (56.952200, 24.104642) · Demo Crew")
      expect(details["Closing position"]).to eq("Position unknown · Demo Crew")
      expect(steps.last[1]).to eq("Closed by Demo Crew: Other")
    end

    it "offers the actions of the board for an open call", :aggregate_failures do
      step(call, 5) { |steps| steps.dispatch(car) }
      step(call, 7, &:arrive)

      actions = panel.css(".call-panel-actions a, .call-panel-actions button").map { |action| action.text.squish }
      expect(actions).to include("Close", "Send another car", "Edit")
      expect(panel.at_css(".call-panel-actions a[href='#{new_call_closing_path(call)}']")["data-turbo-frame"]).to eq("modal")
    end

    it "comes back to the screen of calls after a step taken in it, and to the board after one taken there",
       :aggregate_failures do
      step(call, 5) { |steps| steps.dispatch(car) }
      panel = "http://www.example.com#{calls_path(status: 'open', call: call.id)}"

      post call_arrival_path(call), headers: { "Referer" => panel }
      expect(response).to redirect_to(panel)
      post call_closing_path(call), params: { outcome: "other", note: "" }, headers: { "Referer" => panel }
      expect(response).to redirect_to(panel)
      post call_closing_path(call), params: { outcome: "other", note: "" }
      expect([ response.location, flash[:alert] ]).to eq([ "http://www.example.com/", "The call is closed; no further steps" ])
    end

    it "tells a closed call kept until its day and has no Delete then (DEL-06)", :aggregate_failures do
      step(call, 5) { |steps| steps.cancel("Client called back") }
      sign_in_as(create(:user, :supervisor))

      expect(panel.at_css(".kept-until").text.squish).to eq("Kept until 05.12.2028")
      expect(panel.css("button").map(&:text)).not_to include("Delete")
    end

    it "opens also at the old address of the call" do
      get call_path(call)

      expect(response.parsed_body.at_css("#call-panel h2").text.squish).to eq("#{site.number} Warehouse No. 3")
    end

    it "is empty without a call, and in the view Summary" do
      expect(body.at_css("#call-panel").children.select(&:element?)).to be_empty
      expect(body(view: "summary", call: call.id).at_css("#call-panel section")).to be_nil
    end
  end

  it "has no Delete old calls, which the account menu holds for who may delete" do
    sign_in_as(create(:user, :supervisor))

    expect(body.at_css("main a[href='#{new_call_cleanup_path}']")).to be_nil
    expect(response.parsed_body.at_css(".account-menu a[href='#{new_call_cleanup_path}']").text.squish).to eq("Delete old calls")
  end
end
