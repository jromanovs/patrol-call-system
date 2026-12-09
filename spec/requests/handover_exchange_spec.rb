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

  def hand_over = exchanged { Handover.offer(call, one) }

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
      exchanged { Handover.offer(other, one) }

      expect([ one.handovers.sole.status, other.reload.status ]).to eq(%w[ failed pending ])
    end

    it "takes the same handover once" do
      hand_over
      exchanged { sent.tell("handover.offered", HandoverMessage.offer(sent)) }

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

  describe "what comes back to the principal (HND-06, HND-10, BR-27)" do
    let(:there) { { latitude: 56.9562, longitude: 24.1236, accuracy: 8 } }

    before { hand_over }

    def work_the_call(outcome: "intrusion_confirmed", note: "Back door forced, the police called")
      create(:user, :crew, name: "Example Crewmember-Longname", patrol_car: car)
      exchanged { CallStep.new(taken_call, dispatcher).dispatch(car) }
      create(:car_position, patrol_car: car, latitude: 56.9555, longitude: 24.1201, recorded_at: 1.second.from_now)
      exchanged { CallStep.new(taken_call, dispatcher).arrive(position: there) }
      exchanged { CallStep.new(taken_call, dispatcher).close(outcome, note, position: there) }
    end

    it "gives the call sign, the crew, the positions, the track and the note its rules return", :aggregate_failures do
      two.update!(returned_fields: %w[ call_sign crew_names step_positions track crew_note ])
      work_the_call

      expect(sent).to have_attributes(call_sign: "B-4", crew_names: "Example Crewmember-Longname",
                                      contractor_outcome: "intrusion_confirmed", contractor_note: "Back door forced, the police called")
      # 0.0001 degrees north and east of the site: 12.6 m.
      expect(sent.arrival_position).to include("latitude" => 56.9562, "longitude" => 24.1236, "accuracy" => 8, "distance" => 13)
      expect(sent.closing_position).to include("latitude" => 56.9562)
      expect(sent.track).to contain_exactly(include("latitude" => 56.9555, "longitude" => 24.1201))
    end

    it "gives only the steps and the outcome when no rule is on, and offers the outcome to close the call", :aggregate_failures do
      work_the_call

      expect(sent).to have_attributes(call_sign: nil, crew_names: nil, contractor_note: nil, arrival_position: nil, track: nil,
                                      contractor_outcome: "intrusion_confirmed")
      expect(call.reload).to have_attributes(reported_outcome: "intrusion_confirmed", status: "on_scene")
    end

    # #291: another installation may send a longer note than this one keeps;
    # the message is taken with the note cut, not refused.
    it "takes a note of the contractor longer than 1000 characters cut to them, and offers its outcome", :aggregate_failures do
      exchanged { CallStep.new(taken_call, dispatcher).dispatch(car) }
      exchanged { CallStep.new(taken_call, dispatcher).arrive }
      exchanged { taken.tell("handover.completed", { "number" => taken.number, "outcome" => "false_alarm", "note" => "n" * 1500 }) }

      expect([ sent.status, sent.contractor_note.length, sent.contractor_note.last ]).to eq([ "completed", 1000, "…" ])
      expect([ call.reload.reported_outcome, call.reported_note ]).to eq([ "false_alarm", sent.contractor_note ])
    end

    it "keeps a copy of a photo of the crew, of the same size and digest, only when the rules return photos", :aggregate_failures do
      exchanged { CallStep.new(taken_call, dispatcher).dispatch(car) }
      exchanged { create(:call_photo, call: taken_call) }
      expect(call.photos).to be_empty

      two.update!(returned_fields: %w[ photos ])
      photo = exchanged { create(:call_photo, call: taken_call) }
      copy = call.photos.sole

      expect(copy).to have_attributes(handover: sent, user: nil)
      expect([ copy.image.byte_size, copy.image.checksum ]).to eq([ photo.image.byte_size, photo.image.checksum ])
    end
  end

  # #299: a call the contractor completed has no car of ours to name in its
  # row on the board: the row names the partner, as its state does (BR-31).
  # The dispatcher signs in before the messages, which run requests inside
  # jobs.
  describe "the board of the principal after the contractor's outcome (BR-31)" do
    before do
      sign_in_as(dispatcher)
      hand_over
      exchanged { CallStep.new(taken_call, dispatcher).dispatch(car) }
      exchanged { CallStep.new(taken_call, dispatcher).arrive }
      exchanged { taken.tell("handover.completed", { "number" => taken.number, "outcome" => "false_alarm" }) }
    end

    it "names the partner that reported the outcome in the row of the call" do
      get root_path

      time = I18n.l(call.reload.reported_at, format: "%H:%M")
      expect(response.parsed_body.at_css("##{ActionView::RecordIdentifier.dom_id(call)} .call-report").text.squish)
        .to eq("Demo Security Two reported #{time}: False alarm")
    end
  end

  describe "what the principal requires (HND-11)" do
    before do
      exchanged { one.update!(requires_arrival_position: true, requires_photo: true) }
      hand_over
      exchanged { CallStep.new(taken_call, dispatcher).dispatch(car) }
      exchanged { CallStep.new(taken_call, dispatcher).arrive }
    end

    it "refuses to close the contractor's call without the arrival position and a photo, and says what is missing" do
      expect { CallStep.new(taken_call, dispatcher).close("false_alarm", "") }
        .to raise_error(CallStep::Refused, "Demo Security One requires the position of the arrival and a photo")
      expect(taken_call.status).to eq("on_scene")
    end

    it "closes it once both are there" do
      taken_call.step_positions.create!(step: :arrival, user: dispatcher, latitude: 56.9562, longitude: 24.1236)
      create(:call_photo, call: taken_call)
      exchanged { CallStep.new(taken_call, dispatcher).close("false_alarm", "") }

      expect(taken_call.status).to eq("closed")
    end
  end

  describe "the result of each side (HND-15, BR-29)" do
    before { hand_over }

    it "is suggested from the status, saved for its side and shown to the partner", :aggregate_failures do
      exchanged { sent.withdraw!("Client called back") }
      expect([ sent.suggested_result, taken.suggested_result ]).to eq(%w[ not_made not_made ])

      exchanged { sent.mark!("not_made") }
      expect([ sent.result, sent.partner_result, taken.result, taken.partner_result ]).to eq([ "not_made", nil, nil, "not_made" ])
    end
  end

  it "takes the contractor's status when a withdrawal finds its crew on site (HND-16)", :aggregate_failures do
    hand_over
    exchanged { CallStep.new(taken_call, dispatcher).dispatch(car) }
    CallStep.new(taken_call, dispatcher).arrive
    clear_enqueued_jobs
    allow(Webhook).to receive(:get) do |url, headers|
      get URI(url).path, headers: headers
      [ response.status, response.body ]
    end
    perform_enqueued_jobs(only: [ OutboundEventJob, HandoverSyncJob ]) { sent.withdraw!("Our car is closer") }

    expect([ sent.status, taken.status, taken_call.status ]).to eq(%w[ on_scene on_scene on_scene ])
    expect(sent.arrived_at).to be_present
  end

  it "tells the first principal the further company only when its rule says so (HND-14, BR-27)", :aggregate_failures do
    hand_over
    exchanged { Handover.offer(taken_call, create(:partner, :ready, name: "Demo Security Three")) }
    expect(sent.forwarded_to).to be_nil

    two.update!(returned_fields: %w[ forwarded_to ])
    exchanged { Handover.offer(taken_call, create(:partner, :ready, name: "Demo Security Four")) }
    expect(sent.forwarded_to).to eq("Demo Security Four")
  end

  it "hands a call taken from a partner over further, keeping where it came from (HND-14)", :aggregate_failures do
    hand_over
    three = create(:partner, :ready, name: "Demo Security Three")
    allow(Webhook).to receive(:post).and_return(200)
    further = exchanged { Handover.offer(taken_call, three) }

    expect(further).to have_attributes(parent: taken, direction: "sent", status: "offered")
  end

  it "answers 422 to a step of a handover the receiver does not hold (HND-09)" do
    body = { type: "handover.accepted", timestamp: Time.current.iso8601, data: { number: "no-such" } }.to_json
    post "/exchange/v1/messages", params: body,
                                  headers: Webhook.headers(one.outbound_secret, "evt_x", Time.current, body, key: one.outbound_key)

    expect(response).to have_http_status(:unprocessable_content)
  end
end
