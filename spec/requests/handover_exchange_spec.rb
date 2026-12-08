require "rails_helper"

# HND-01 ... HND-14: a call handed over between two installations. As in the
# test of the exchange, the database holds both: "one" is the principal's
# record of the contractor, "two" the contractor's record of the principal.
RSpec.describe "A handover between two installations" do
  include_context "without the seeded records"

  let(:one) { create(:partner, name: "Demo Security Two") }
  let(:two) { create(:partner, name: "Demo Security One", accepts_calls: true) }
  let(:site) do
    create(:guarded_site, name: "Demo Shop 14", address: create(:address, full_address: "Tērbatas iela 14, Rīga, LV-1011",
                                                                         latitude: 56.9561, longitude: 24.1235))
  end
  let(:call) { create(:alarm_call, guarded_site: site, priority: :high, alarm_type: :intrusion, sensor_zone: 2) }

  def dispatcher = (@dispatcher ||= create(:user))

  def car = (@car ||= create(:patrol_car, call_sign: "B-4"))

  before do
    Api::ExchangeController::COUNTS.clear
    key_for_two, secret_for_two = two.issue_key
    key_for_one, secret_for_one = one.issue_key
    one.update!(outbound_key_given: key_for_two, outbound_secret_given: secret_for_two)
    two.update!(outbound_key_given: key_for_one, outbound_secret_given: secret_for_one)
    allow(Webhook).to receive(:post) do |_url, headers, body|
      post "/exchange/v1/messages", params: body, headers: headers
      response.status
    end
  end

  def exchanged(&) = perform_enqueued_jobs(only: OutboundEventJob, &)

  def hand_over = exchanged { Handover.offer(call, one, by: dispatcher) }

  def sent = one.handovers.sole.reload

  def taken = two.handovers.sole.reload

  def taken_call = taken.call.reload

  describe "handing over (HND-01, HND-03)" do
    it "makes a call of the origin partner at the contractor, waiting, with a copy of the site by occurrence", :aggregate_failures do
      one.update!(shared_fields: %w[ site_name site_number ])
      hand_over

      expect(sent).to have_attributes(direction: "sent", status: "offered", call:)
      expect(call.reload.status).to eq("pending")
      expect(taken).to have_attributes(direction: "received", status: "offered", number: sent.number)
      expect(taken_call).to have_attributes(origin: "partner", status: "pending", guarded_site: nil, priority: "high",
                                            alarm_type: "intrusion", latitude: site.address.latitude, longitude: site.address.longitude)
      expect(taken_call.site_copy).to include("address_text" => "Tērbatas iela 14, Rīga, LV-1011", "name" => "Demo Shop 14",
                                              "number" => site.number)
      expect(taken_call.sensor_zone).to be_nil
    end

    it "names the partner's site by site list", :aggregate_failures do
      one.update!(cooperation: :site_list)
      exchanged { SiteShare.create!(partner: one, guarded_site: site) }
      hand_over

      expect(taken_call.partner_site).to eq(two.partner_sites.find_by!(site_ref: site.number))
      expect(taken_call.site_copy).to be_nil
    end

    it "gives the zone only when it is ticked (BR-27)" do
      one.update!(shared_fields: %w[ zone ])
      hand_over

      expect(taken_call.sensor_zone).to eq(2)
    end
  end

  describe "a call refused at once (HND-04, HND-13)" do
    it "fails at once when the partner takes no calls", :aggregate_failures do
      two.update!(accepts_calls: false)
      hand_over

      expect(sent.status).to eq("failed")
      expect(two.exchange_records.last.status).to eq(403)
      expect(Call.where(origin: :partner)).to be_empty
    end

    it "fails at once for a site the partner never got by site list" do
      one.update!(cooperation: :site_list)
      two.update!(cooperation: :site_list)
      hand_over

      expect([ sent.status, two.exchange_records.last.status ]).to eq([ "failed", 422 ])
    end

    it "fails after the whole schedule when the partner does not answer, and the call waits" do
      allow(Webhook).to receive(:post).and_return(nil)
      CallStep.new(call, dispatcher).dispatch(car)
      CallStep.new(call.reload, dispatcher).cancel("")
      other = create(:alarm_call, guarded_site: site)
      exchanged { Handover.offer(other, one, by: dispatcher) }

      expect([ one.handovers.sole.status, other.reload.status ]).to eq(%w[ failed pending ])
    end

    it "takes the same handover once" do
      hand_over
      exchanged { sent.send(:tell, "handover.offered", sent.offer_message) }

      expect(Call.where(origin: :partner).count).to eq(1)
    end
  end

  describe "the contractor's answers and steps (HND-05, BR-31)" do
    before { hand_over }

    it "accepts, and the principal is told", :aggregate_failures do
      exchanged { taken.accept! }

      expect([ taken.status, sent.status ]).to eq(%w[ accepted accepted ])
      expect(sent.accepted_at).to be_present
    end

    it "refuses with a reason: the contractor's call is cancelled and the principal's waits", :aggregate_failures do
      exchanged { taken.refuse!("No free car in Rīga") }

      expect(taken_call).to have_attributes(status: "cancelled", cancellation_reason: "No free car in Rīga")
      expect(sent).to have_attributes(status: "rejected", reason: "No free car in Rīga")
      expect(call.reload.status).to eq("pending")
    end

    it "accepts by sending a car, and the principal's call without a car follows each step", :aggregate_failures do
      exchanged { CallStep.new(taken_call, dispatcher).dispatch(car) }
      expect([ taken.status, sent.status, call.reload.status ]).to eq(%w[ accepted accepted dispatched ])
      expect(sent.dispatched_at).to be_present

      exchanged { CallStep.new(taken_call, dispatcher).accept }
      expect([ sent.crew_accepted_at.present?, call.reload.status ]).to eq([ true, "accepted" ])

      exchanged { CallStep.new(taken_call, dispatcher).arrive }
      expect([ sent.status, call.reload.status ]).to eq(%w[ on_scene on_scene ])

      exchanged { CallStep.new(taken_call, dispatcher).close("false_alarm", "") }
      expect([ taken.status, sent.status, call.reload.status ]).to eq(%w[ completed completed on_scene ])
    end

    it "leaves the status of a principal's call that has its own car to that car" do
      CallStep.new(call, dispatcher).dispatch(create(:patrol_car, call_sign: "P-12"))
      exchanged { CallStep.new(taken_call, dispatcher).dispatch(car) }
      exchanged { CallStep.new(taken_call, dispatcher).arrive }

      expect([ sent.status, call.reload.status ]).to eq(%w[ on_scene dispatched ])
    end
  end

  describe "withdrawal (HND-07, HND-08, BR-28)" do
    before { hand_over }

    it "withdraws before the contractor sent a car, and cancels its call", :aggregate_failures do
      exchanged { sent.withdraw!("Client called back") }

      expect([ sent.status, taken.status ]).to eq(%w[ withdrawn withdrawn ])
      expect(taken_call).to have_attributes(status: "cancelled", cancellation_reason: "Client called back")
    end

    it "recalls after the contractor sent a car, and its car is free", :aggregate_failures do
      exchanged { CallStep.new(taken_call, dispatcher).dispatch(car) }
      exchanged { sent.reload.withdraw!("Our car is closer") }

      expect([ sent.status, taken.status, taken_call.status, car.reload.status ]).to eq(%w[ recalled recalled cancelled available ])
    end

    it "refuses after the arrival", :aggregate_failures do
      exchanged { CallStep.new(taken_call, dispatcher).dispatch(car) }
      exchanged { CallStep.new(taken_call, dispatcher).arrive }

      expect { sent.reload.withdraw!("Too late") }.to raise_error(Handover::Refused, "The crew is on site: the call-out cannot be withdrawn")
      expect(taken.status).to eq("on_scene")
    end

    it "withdraws the handovers that can still be withdrawn when the principal cancels the call" do
      exchanged { CallStep.new(call, dispatcher).cancel("Client called back") }

      expect([ sent.status, taken_call.status ]).to eq(%w[ withdrawn cancelled ])
    end
  end

  it "hands a call taken from a partner over further, keeping where it came from (HND-14)", :aggregate_failures do
    hand_over
    three = create(:partner, :ready, name: "Demo Security Three")
    allow(Webhook).to receive(:post).and_return(200)
    further = exchanged { Handover.offer(taken_call, three, by: dispatcher) }

    expect(further).to have_attributes(parent: taken, direction: "sent", status: "offered")
  end

  it "answers 422 to a step of a handover the receiver does not hold (HND-09)" do
    body = { type: "handover.accepted", timestamp: Time.current.iso8601, data: { number: "no-such" } }.to_json
    post "/exchange/v1/messages", params: body,
                                  headers: Webhook.headers(one.outbound_secret, "evt_x", Time.current, body, key: one.outbound_key)

    expect(response).to have_http_status(:unprocessable_content)
  end
end
