require "rails_helper"

# #178: the crew reports the result, the dispatcher closes the call with it;
# or the crew closes it, as the administrator sets.
RSpec.describe "The report of the crew and the closing by the dispatcher" do
  include_context "without the seeded records"

  let(:dispatcher) { create(:user) }
  let(:car) { create(:patrol_car, call_sign: "P-103") }
  let(:crew) { create(:user, :crew, patrol_car: car) }
  let(:call) { create(:alarm_call, guarded_site: create(:guarded_site, name: "Kekava Logistics Centre")) }
  let(:at) { 1.minute.from_now.change(sec: 0) }

  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
    CallStep.new(call, dispatcher).dispatch(car)
    CallStep.new(call.reload, dispatcher).arrive
  end

  def page = response.parsed_body

  def report(outcome = "false_alarm", note = "Sensor fault in zone 7")
    travel_to(at) { CallStep.new(call.reload, crew).report(outcome, note) }
  end

  def hour = at.strftime("%H:%M")

  describe "on the crew's phone" do
    before { sign_in_as(crew) }

    it "makes the third step Report the result, in a dialog of five outcomes none chosen and a note", :aggregate_failures do
      get crew_path
      step = page.at_css(".crew-bar [data-step]")
      expect([ step["data-step"], step.text.squish, step["href"], step["data-turbo-frame"] ])
        .to eq([ "report", "Report the result", new_call_report_path(call), "modal" ])

      get new_call_report_path(call), headers: { "Turbo-Frame" => "modal" }
      dialog = page.at_css("turbo-frame#modal dialog")
      expect(dialog.css("input[name=outcome][type=radio]").map { |choice| [ choice["value"], choice["checked"] ] })
        .to eq(call.outcome_choices.map { |outcome| [ outcome, nil ] })
      expect([ dialog.at_css("textarea[name=note]"), dialog.at_css("[type=submit]")["value"] ]).to match([ be_present, "Send the report" ])
    end

    # #291: the note is limited as the closing note is, and the dialog says so.
    it "says the limit of the note in the dialog of the report and takes no longer text", :aggregate_failures do
      get new_call_report_path(call), headers: { "Turbo-Frame" => "modal" }
      note = page.at_css("textarea[name=note]")

      expect(note["maxlength"]).to eq("1000")
      expect(page.at_css("##{note['aria-describedby']}").text).to eq("Up to 1000 characters, e.g. Sensor fault in zone 7")
    end

    it "takes the report, keeps the call on site, frees the car and shows what was reported, to change it", :aggregate_failures do
      post call_report_path(call), params: { outcome: "false_alarm", note: "Sensor fault in zone 7" }
      expect(response).to redirect_to(crew_path)
      expect([ call.reload.status, call.reported_outcome, car.reload.status ]).to eq(%w[ on_scene false_alarm available ])

      get crew_path
      expect(page.at_css(".crew-reported").text.squish).to include("Reported", "False alarm", "Sensor fault in zone 7", "Change the report")
      expect(page.at_css(".crew-bar [data-step]")).to be_nil
    end

    it "keeps the closing of the crew as today when the administrator lets the crew close" do
      Setting.current.update!(closer: "crew")
      get crew_path

      expect(page.at_css(".crew-bar [data-step]")["data-step"]).to eq("close")
    end
  end

  describe "on the board" do
    before { sign_in_as(dispatcher) }

    def row = page.at_css("##{ActionView::RecordIdentifier.dom_id(call)}")

    it "says who reported what and when, and closes with that outcome in one press or opens the choice", :aggregate_failures do
      report
      get root_path

      expect(row.at_css(".call-report").text.squish).to eq("P-103 reported #{hour}: False alarm. Sensor fault in zone 7")
      close = row.at_css("form[action='#{call_closing_path(call)}']")
      expect([ close.at_css("button").text.squish, close.at_css("input[name=outcome]")["value"] ]).to eq([ "Close: False alarm", "false_alarm" ])
      expect(row.at_css("a[href='#{new_call_closing_path(call)}']").text.squish).to eq("Other outcome")

      post call_closing_path(call), params: { outcome: "false_alarm" }
      expect([ call.reload.status, call.outcome, call.closed_by ]).to eq([ "closed", "false_alarm", dispatcher ])
    end

    it "shows the last report when the crew changed it" do
      report
      report("technical_fault", "Battery low")
      get root_path

      expect(row.at_css(".call-report").text.squish).to eq("P-103 reported #{hour}: Technical fault. Battery low")
    end

    it "tells in the row of the reported call where its car is now" do
      report
      CallStep.new(create(:alarm_call, guarded_site: create(:guarded_site, name: "Demo Pharmacy")), dispatcher).dispatch(car)
      get root_path

      expect(row.at_css(".call-report").text.squish)
        .to eq("P-103 reported #{hour}: False alarm. Sensor fault in zone 7. P-103 is now sent to Demo Pharmacy")
    end
  end

  it "names on the page of the call who reported and who closed", :aggregate_failures do
    report
    CallStep.new(call.reload, dispatcher).close("false_alarm", "")
    sign_in_as(dispatcher)
    get call_path(call)

    # #179: the steps of the call in its panel, the note of the crew among its details.
    expect(page.css("#call-panel ol.call-steps .step-words").map(&:text))
      .to include("Reported by Demo Crew: False alarm", "Closed by Demo Dispatcher: False alarm")
    expect(page.at_css("#call-panel dl.details").text.squish).to include("Note of the crew Sensor fault in zone 7")
  end

  it "counts in the statistics the calls closed on a report of the crew and those closed with another outcome" do
    report
    CallStep.new(call.reload, dispatcher).close("technical_fault", "")
    sign_in_as(create(:user, :supervisor))
    get calls_path(view: "summary", from: "2026-01-01", to: "2026-12-31")

    expect(page.at_css("#by-outcome .reports").text.squish).to eq("Closed on a report of the crew: 1, with another outcome: 1.")
  end

  describe "the setting" do
    it "is the administrator's: who closes a call", :aggregate_failures do
      sign_in_as(create(:user, :administrator))
      get settings_path
      expect(page.css("section[aria-labelledby=closer-title] input[name=closer]").map { |choice| [ choice["value"], choice["checked"] ] })
        .to eq([ [ "dispatcher", "checked" ], [ "crew", nil ] ])

      patch settings_closer_path, params: { closer: "crew" }
      expect([ Setting.current.closer, flash[:notice] ]).to eq([ "crew", "The crew closes its calls" ])
    end

    it "is changed by nobody else" do
      sign_in_as(dispatcher)
      patch settings_closer_path, params: { closer: "crew" }

      expect(Setting.current.closer).to eq("dispatcher")
    end
  end
end
