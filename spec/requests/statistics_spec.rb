require "rails_helper"

# #179: the view Summary of the screen Calls, over the calls of its filter
# (CALC-01 ... CALC-04); the old address of the statistics leads to it.
RSpec.describe "Statistics" do
  include_context "without the seeded records"

  let(:site) { create(:guarded_site, name: "Warehouse No. 3") }
  let(:car) { create(:patrol_car, call_sign: "P-12") }
  let(:now) { Time.zone.local(2026, 12, 5, 19, 0) }

  before do
    travel_to(now)
    sign_in_as(create(:user))
  end

  def summary(**params)
    get calls_path, params: { view: "summary", **params }
    response.parsed_body
  end

  def figure(body, name) = body.at_css("#figure-#{name}").css(".figure-value, .figure-before").map { |part| part.text.squish }

  def bars(body, section) = body.css("##{section} .bar").map { |bar| bar.css(".bar-name, .bar-value").map { |part| part.text.squish } }

  def received(at, status: "pending", arrival: nil, outcome: nil, accepted: nil, priority: :critical)
    create(:alarm_call, guarded_site: site, priority:, received_at: at).tap do |call|
      call.update_columns(status: Call.statuses.fetch(status), outcome: outcome && Call.outcomes.fetch(outcome),
                          patrol_car_id: car.id, arrived_at: arrival && at + arrival.minutes,
                          dispatched_at: accepted && at, accepted_at: accepted && at + accepted.minutes)
    end
  end

  describe "the four figures, each beside the period before" do
    before do
      received(now - 1.day, status: "closed", arrival: 10, outcome: "false_alarm", accepted: 2)
      received(now - 2.days, status: "closed", arrival: 20, outcome: "intrusion_confirmed", accepted: 6)
      received(now - 3.days)
      received(now - 31.days, status: "closed", arrival: 30, outcome: "false_alarm", accepted: 1)
    end

    it "counts the calls, the time to arrival, the false alarms and the late acceptances (CALC-01 ... CALC-03)",
       :aggregate_failures do
      body = summary

      expect(figure(body, "calls")).to eq([ "3", "The 30 days before: 1" ])
      expect(figure(body, "arrival")).to eq([ "15.0 min", "The 30 days before: 30.0 min" ])
      expect(figure(body, "false-alarms")).to eq([ "50.0 %", "The 30 days before: 100.0 %" ])
      expect(body.at_css("#figure-false-alarms .figure-note").text.squish).to eq("1 of 2 closed calls")
      expect(figure(body, "late")).to eq([ "1", "The 30 days before: 0" ])
    end

    it "agrees with the count of the list for the same filter", :aggregate_failures do
      expect(figure(summary(status: "closed"), "calls").first).to eq("2")

      get calls_path, params: { status: "closed" }
      expect(response.parsed_body.at_css("p.count").text.squish).to start_with("2 calls")
    end

    it "opens the list with the same choice by the figure of the calls and of the false alarms", :aggregate_failures do
      body = summary(status: "closed")

      expect(body.at_css("a#figure-calls")["href"]).to eq(calls_path(status: "closed"))
      expect(body.at_css("a#figure-false-alarms")["href"]).to eq(calls_path(status: "closed", outcome: %w[ false_alarm ]))
    end

    it "takes the day before for today" do
      expect(figure(summary(period: "today"), "calls")).to eq([ "0", "The day before: 1" ])
    end
  end

  describe "the bars" do
    before { received(now - 1.day, status: "closed", arrival: 10, outcome: "false_alarm", accepted: 2) }

    it "count each state and each outcome of the closed calls (CALC-01)", :aggregate_failures do
      body = summary

      expect(bars(body, "by-state")).to include([ "Closed", "1" ], [ "Pending", "0" ])
      expect(bars(body, "by-outcome")).to include([ "False alarm", "1" ], [ "Intrusion confirmed", "0" ])
      expect(body.at_css("#by-outcome .reports").text.squish).to eq("Closed on a report of the crew: 0, with another outcome: 0.")
    end

    it "tell the time to arrival by priority and by car on one scale, and the acceptance (CALC-02)", :aggregate_failures do
      body = summary

      expect(bars(body, "arrival-by-priority")).to eq([ [ "Critical", "10.0" ], [ "High", "-" ], [ "Normal", "-" ],
                                                        [ "Low", "-" ] ])
      expect(bars(body, "arrival-by-car")).to eq([ [ "P-12", "10.0" ] ])
      expect(body.at_css("#arrival .acceptance").text.squish).to eq("Accepted: 1 call, on average 2.0 min after the dispatch.")
    end

    it "count the calls of each day and the sites with most false alarms (CALC-04)", :aggregate_failures do
      body = summary

      expect(body.css("#by-day .day-bar").size).to eq(30)
      expect(body.at_css("#by-day .day-bar[aria-label^='04.12.2026']")["aria-label"]).to eq("04.12.2026: 1 call")
      expect(bars(body, "false-alarm-sites")).to eq([ [ "#{site.number} Warehouse No. 3", "1" ] ])
    end

    it "open the list with that choice", :aggregate_failures do
      body = summary(status: "closed")
      link = ->(section, name) { body.at_css("##{section} a.bar:contains('#{name}')")["href"] }

      expect(link.call("by-outcome", "False alarm")).to eq(calls_path(status: "closed", outcome: %w[ false_alarm ]))
      expect(link.call("arrival-by-priority", "Critical")).to eq(calls_path(status: "closed", priority: %w[ critical ]))
      expect(link.call("arrival-by-car", "P-12")).to eq(calls_path(status: "closed", car_id: car.id))
      expect(link.call("false-alarm-sites", "Warehouse")).to eq(calls_path(status: "closed", outcome: %w[ false_alarm ],
                                                                          site_id: site.id))
      expect(body.at_css("#by-day a.day-bar[aria-label^='04.12.2026']")["href"])
        .to eq(calls_path(status: "closed", from: "2026-12-04", to: "2026-12-04"))
    end
  end

  it "shows a dash, not an error, without arrivals or closed calls (CALC-02, CALC-03)", :aggregate_failures do
    received(now - 1.day)
    body = summary

    expect(figure(body, "arrival").first).to eq("-")
    expect(figure(body, "false-alarms").first).to eq("-")
    expect(body.at_css("#arrival .acceptance").text.squish).to eq("Accepted: 0 calls.")
    expect(body.at_css("#false-alarm-sites").text).to include("No false alarms")
  end

  it "names an N of sites outside 1 to 50 in the address (CALC-04)" do
    expect(summary(top: "0").at_css(".field-error").text).to eq("Number of sites must be from 1 to 50")
  end

  it "keeps the filter in the switch of the views, and has no list and no pager", :aggregate_failures do
    body = summary(status: "closed")

    # EXP-01: the call-outs of partners are the third view, with filters of their own.
    expect(body.css("nav.views a").to_h { |link| [ link.text, link["href"] ] })
      .to eq("List" => calls_path(status: "closed"), "Summary" => calls_path(status: "closed", view: "summary"),
             "Partners" => call_outs_path)
    expect(body.at_css("nav.views a[aria-current=page]").text).to eq("Summary")
    expect(body.at_css("table.calls-table, nav.pager")).to be_nil
  end

  it "leads the old address with its filter to the view Summary", :aggregate_failures do
    get statistics_path, params: { status: "closed", from: "2026-11-01", top: "9" }

    expect(response).to redirect_to(calls_path(view: "summary", status: "closed", from: "2026-11-01", top: "9"))
  end

  it "sends a visitor without a sign-in to the sign-in page" do
    delete session_path
    get statistics_path

    expect(response).to redirect_to(new_session_path)
  end
end
