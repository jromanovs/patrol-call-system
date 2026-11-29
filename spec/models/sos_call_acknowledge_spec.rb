require "rails_helper"

# UPD-13: a request loads the call first and acknowledges it then; what other
# requests did to the call between the two counts.
RSpec.describe SosCall, "#acknowledge" do
  let(:call) { create(:sos_call, raised_by: create(:patrol_car)) }
  let(:dispatcher) { create(:user) }
  let(:late) { create(:user) }
  let!(:loaded) { described_class.find(call.id) }

  it "changes nothing once another request acknowledged the call, and is answered as an acknowledgement", :aggregate_failures do
    seen = 1.minute.from_now.change(usec: 0)
    travel_to(seen) { call.acknowledge(dispatcher) }

    travel_to(seen + 1.minute) do
      expect { expect(loaded.acknowledge(late)).to be(true) }.not_to have_broadcasted_to("sos:en")
    end
    expect(call.reload).to have_attributes(acknowledged_at: seen, acknowledged_by: dispatcher)
  end

  it "changes nothing once a car was sent", :aggregate_failures do
    CallStep.new(call, dispatcher).dispatch(create(:patrol_car))

    expect(loaded.acknowledge(late)).to be(true)
    expect(call.reload.acknowledged_by).to eq(dispatcher)
  end

  it "is made for a further signal, though the request had loaded the call as acknowledged (BR-21)", :aggregate_failures do
    call.acknowledge(dispatcher)
    loaded.reload
    described_class.signal(call.raised_by, {})

    expect(loaded.acknowledge(late)).to be(true)
    expect(call.reload.acknowledged_by).to eq(late)
  end

  it "is refused once the call is cancelled (BR-7)", :aggregate_failures do
    CallStep.new(call, dispatcher).cancel("Pressed by mistake")

    expect(loaded.acknowledge(late)).to be(false)
    expect(loaded.errors.full_messages).to eq([ "A closed or cancelled call cannot be changed" ])
    expect(call.reload.acknowledged_at).to be_nil
  end
end
