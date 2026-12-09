require "rails_helper"

# #178: the crew reports the result and the dispatcher closes the call, or the
# crew closes it, as the administrator sets.
RSpec.describe CallStep do
  include_context "without the seeded records"

  let(:dispatcher) { create(:user) }
  let(:car) { create(:patrol_car, call_sign: "P-12") }
  let(:crew) { create(:user, :crew, patrol_car: car) }
  let(:call) { on_site(create(:alarm_call)) }

  def on_site(call)
    described_class.new(call, dispatcher).dispatch(car)
    described_class.new(call.reload, dispatcher).arrive
    call.reload
  end

  def crew_step = described_class.new(call.reload, crew)

  def closer(who) = Setting.current.update!(closer: who)

  it "lets the dispatcher close unless the administrator says otherwise" do
    expect(Setting.current.closer).to eq("dispatcher")
  end

  it "takes the crew's report: the call stays on site with it, and its car is free for a new call", :aggregate_failures do
    freeze_time do
      crew_step.report("false_alarm", "Sensor fault in zone 7")

      expect(call.reload).to have_attributes(status: "on_scene", reported_outcome: "false_alarm",
                                             reported_note: "Sensor fault in zone 7", reported_at: Time.current, reported_by: crew)
      expect(car.reload.status).to eq("available")
    end
  end

  it "keeps the last report when the crew changes it before the closing", :aggregate_failures do
    crew_step.report("false_alarm", "")
    crew_step.report("technical_fault", "Battery low")

    expect(call.reload.values_at(:reported_outcome, :reported_note)).to eq(%w[ technical_fault Battery\ low ])
  end

  it "refuses a report without an outcome, of an outcome of another kind of call, or of a call not on site",
     :aggregate_failures do
    expect { crew_step.report("", "") }.to raise_error(CallStep::Refused)
    expect { crew_step.report("help_given", "") }.to raise_error(CallStep::Refused, "Reported outcome is only for a crew's SOS")

    other = create(:alarm_call)
    described_class.new(other, dispatcher).dispatch(create(:patrol_car))
    expect { described_class.new(other.reload, crew).report("false_alarm", "") }.to raise_error(CallStep::Refused)
  end

  # #291: the note of a report is limited as the closing note is.
  it "refuses a note longer than 1000 characters, as a closing note, and leaves the call unreported", :aggregate_failures do
    expect { crew_step.report("false_alarm", "n" * 1001) }
      .to raise_error(CallStep::Refused, "Reported note is too long (maximum is 1000 characters)")
    expect([ call.reload.reported_outcome, car.reload.status ]).to eq([ nil, "on_scene" ])
  end

  # #291: a note kept before the limit does not stop the steps of its call.
  it "closes a call whose report kept a longer note before the limit" do
    crew_step.report("false_alarm", "")
    call.update_columns(reported_note: "n" * 1500)
    described_class.new(call.reload, dispatcher).close("false_alarm", "")

    expect(call.reload.status).to eq("closed")
  end

  it "refuses the crew's closing while the dispatcher closes, and follows the setting when it changes", :aggregate_failures do
    expect { crew_step.close("false_alarm", "") }.to raise_error(CallStep::Refused, "The dispatcher closes this call: report the result")

    closer("crew")
    crew_step.close("false_alarm", "")
    expect([ call.reload.status, call.closed_by, car.reload.status ]).to eq([ "closed", crew, "available" ])
  end

  it "closes a reported call by the dispatcher, who is named, and leaves busy the car that serves a new call", :aggregate_failures do
    crew_step.report("false_alarm", "")
    described_class.new(create(:alarm_call), dispatcher).dispatch(car)
    described_class.new(call.reload, dispatcher).close("false_alarm", "")

    expect([ call.reload.status, call.closed_by, car.reload.status ]).to eq([ "closed", dispatcher, "dispatched" ])
  end

  it "has the car serve its new call, not the reported one, and lets a car with a reported call only go out of service",
     :aggregate_failures do
    crew_step.report("false_alarm", "")
    expect(car.reload.update(status: :out_of_service)).to be(true)

    car.update!(status: :available)
    fresh = create(:alarm_call)
    described_class.new(fresh, dispatcher).dispatch(car)
    expect(car.reload.active_call).to eq(fresh)
  end
end
