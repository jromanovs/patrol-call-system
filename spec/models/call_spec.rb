require "rails_helper"

RSpec.describe Call do
  it { is_expected.to define_enum_for(:priority).with_values(low: 0, normal: 1, high: 2, critical: 3) }

  it { is_expected.to define_enum_for(:status).with_values(pending: 0, dispatched: 1, accepted: 5, on_scene: 2, closed: 3, cancelled: 4) }

  it "never saves an object of the base class" do
    call = described_class.new(guarded_site: create(:guarded_site), registered_by: create(:user), priority: :normal)

    expect(call.save).to be(false)
  end

  # 2.6: the class is abstract. It says of no call what the call is; every
  # kind of call says that of itself.
  it "leaves the summary and the detail of a call to its kinds", :aggregate_failures do
    call = described_class.new

    expect { call.summary }.to raise_error(NotImplementedError, "Call leaves summary to its subclasses")
    expect { call.detail }.to raise_error(NotImplementedError, "Call leaves detail to its subclasses")
  end

  it "has both given by every kind of call itself", :aggregate_failures do
    Rails.application.eager_load!
    kinds = described_class.subclasses

    expect(kinds.map(&:name)).to contain_exactly("AlarmCall", "ClientCall", "SosCall")
    expect(kinds.flat_map { |kind| %i[ summary detail ].map { |word| kind.instance_method(word).owner } }).to match_array(kinds * 2)
  end

  describe "origin (BR-24)" do
    it { is_expected.to define_enum_for(:origin).with_values(user: 0, system: 1, partner: 2, crew: 3).with_prefix(:from) }

    it "is a dispatcher for a call at a site and the crew for a crew's SOS", :aggregate_failures do
      expect([ create(:alarm_call), create(:client_call), create(:sos_call) ].map(&:origin)).to eq(%w[ user user crew ])
    end

    it "is never changed once the call is registered" do
      call = create(:alarm_call)

      expect { call.update(origin: :system) }.to raise_error(ActiveRecord::ReadonlyAttributeError)
    end

    it "needs who registered a dispatcher's call, and nobody for one of an external system or a partner",
       :aggregate_failures do
      own = build(:alarm_call, registered_by: nil)

      expect(own).not_to be_valid
      expect(own.errors.of_kind?(:registered_by, :blank)).to be(true)
      expect(build(:alarm_call, :from_system)).to be_valid
      expect(build(:client_call, registered_by: nil, origin: :partner)).to be_valid
    end

    it "is the crew for a crew's SOS and for nothing else", :aggregate_failures do
      expect(build(:sos_call, origin: :user)).not_to be_valid
      expect(build(:alarm_call, origin: :crew)).not_to be_valid
    end

    it "is held by the database too", :aggregate_failures do
      own = create(:alarm_call)
      sent = create(:alarm_call, :from_system)

      expect { described_class.transaction(requires_new: true) { own.update_columns(registered_by_id: nil) } }
        .to raise_error(ActiveRecord::StatementInvalid, /calls_site/)
      expect { described_class.transaction(requires_new: true) { described_class.where(id: own.id).update_all(origin: 3) } }
        .to raise_error(ActiveRecord::StatementInvalid, /calls_origin/)
      expect(sent.reload.registered_by).to be_nil
    end
  end

  describe "external system (EXT-02, BR-25)" do
    let(:system) { create(:external_system) }

    it "is needed with the number of the alarm for a call of the origin system", :aggregate_failures do
      call = build(:alarm_call, registered_by: nil, origin: :system)

      expect(call).not_to be_valid
      expect(call.errors.details.slice(:external_system, :external_id))
        .to eq(external_system: [ { error: :blank } ], external_id: [ { error: :blank } ])
    end

    it "is not given to a call of any other origin", :aggregate_failures do
      call = build(:alarm_call, external_system: system, external_id: "A-1")

      expect(call).not_to be_valid
      expect(call.errors.details.slice(:external_system, :external_id))
        .to eq(external_system: [ { error: :present } ], external_id: [ { error: :present } ])
    end

    it { is_expected.to validate_length_of(:external_id).is_at_most(100) }

    it "takes a number once from one system, and the same number from another", :aggregate_failures do
      create(:alarm_call, :from_system, external_system: system, external_id: "A-7")

      expect(build(:alarm_call, :from_system, external_system: system, external_id: "A-7")).not_to be_valid
      expect(build(:alarm_call, :from_system, external_id: "A-7")).to be_valid
    end

    it "is never changed once the call is registered" do
      call = create(:alarm_call, :from_system)

      expect { call.update(external_id: "A-8") }.to raise_error(ActiveRecord::ReadonlyAttributeError)
    end

    it "is held by the database too", :aggregate_failures do
      call = create(:alarm_call, :from_system, external_id: "A-9")
      twin = create(:alarm_call, :from_system, external_system: call.external_system, external_id: "A-10")

      expect { described_class.transaction(requires_new: true) { described_class.where(id: call.id).update_all(external_id: nil) } }
        .to raise_error(ActiveRecord::StatementInvalid, /calls_external/)
      expect { described_class.transaction(requires_new: true) { described_class.where(id: twin.id).update_all(external_id: "A-9") } }
        .to raise_error(ActiveRecord::RecordNotUnique)
    end
  end

  describe "status transitions (2.10)" do
    it "knows which status may follow which", :aggregate_failures do
      expect(described_class.next_statuses("pending")).to eq(%w[dispatched cancelled])
      expect(described_class.next_statuses("dispatched")).to eq(%w[accepted on_scene cancelled])
      expect(described_class.next_statuses("accepted")).to eq(%w[on_scene cancelled])
      expect(described_class.next_statuses("on_scene")).to eq(%w[closed])
      expect(described_class.next_statuses("closed")).to eq([])
    end

    it "refuses a status that may not follow the current one", :aggregate_failures do
      call = create(:client_call)

      expect(call.update(status: :closed)).to be(false)
      expect(call.errors[:status]).to include("cannot change from pending to closed")
    end
  end

  describe "#fresh? (DYN-10)" do
    it "holds for the first seconds after a call is received, and no longer", :aggregate_failures do
      call = create(:alarm_call)

      expect(call).to be_fresh
      travel(described_class::FRESH - 1.second) { expect(call).to be_fresh }
      travel(described_class::FRESH + 1.second) { expect(call).not_to be_fresh }
    end

    # A call may be registered with an earlier time of receipt: it comes to
    # the board now all the same.
    it "counts from the registration of the call, not from the time it is said to have been received" do
      call = create(:alarm_call, received_at: 10.minutes.ago)

      expect(call).to be_fresh
    end

    it "lasts longer than the three pulses of the card and well under a minute" do
      expect(described_class::FRESH).to be_between(3.seconds, 30.seconds)
    end
  end

  describe "#arrival (DSP-03, DSP-05, CRW-06)" do
    # The reminders go to a crew of ours: the call has its own car (BR-31).
    let(:call) { create(:alarm_call, patrol_car: create(:patrol_car)) }
    let(:now) { Time.zone.local(2026, 10, 3, 6, 0) }

    def state(status, sent_minutes_ago = nil)
      call.update_columns(status: described_class.statuses.fetch(status), dispatched_at: sent_minutes_ago&.minutes&.before(now))
      call.arrival(now)
    end

    it "names the state of the car: waiting, sent, unanswered after 5 minutes, on the way once accepted, on site",
       :aggregate_failures do
      expect(state("pending")).to eq("waiting")
      expect(state("dispatched", 4)).to eq("sent")
      expect(state("dispatched", 5)).to eq("unanswered")
      expect(state("accepted", 9)).to eq("on-the-way")
      expect(state("on_scene", 9)).to eq("on-site")
    end

    it "tells an arrival marked far from the site, or without a position, from one on site (CRW-09)",
       :aggregate_failures do
      arrival = create(:step_position, call:, distance: 200)
      create(:step_position, call:, step: :closing, distance: 5000)
      expect(state("on_scene", 9)).to eq("on-site")

      arrival.update!(distance: 201)
      expect(call.reload.arrival(now)).to eq("far")

      arrival.update!(latitude: nil, longitude: nil, accuracy: nil, distance: nil)
      expect(call.reload.arrival(now)).to eq("no-position")
    end
  end

  it "counts the response time in minutes with one decimal (2.10)" do
    call = build(:client_call, received_at: Time.zone.local(2026, 10, 2, 9, 0), arrived_at: Time.zone.local(2026, 10, 2, 9, 12, 30))

    expect(call.response_minutes).to eq(12.5)
  end

  it do
    expect(described_class.new).to define_enum_for(:outcome)
      .with_values(false_alarm: 0, intrusion_confirmed: 1, fire_confirmed: 2, technical_fault: 3, other: 4, help_given: 5)
  end

  it "stays as it is once closed or cancelled (BR-7)", :aggregate_failures do
    call = create(:client_call)
    call.update_column(:status, described_class.statuses[:cancelled])

    expect(call.update(priority: :low)).to be(false)
    expect(call.errors[:base]).to include("A closed or cancelled call cannot be changed")
  end

  it "is deleted only when closed or cancelled (BR-8)", :aggregate_failures do
    calls = described_class.statuses.to_h do |status, value|
      [ status, create(:client_call, received_at: 25.months.ago).tap { |call| call.update_column(:status, value) } ]
    end

    calls.values_at(*described_class::ACTIVE).each do |active|
      expect(active.destroy).to be(false), active.status
      expect(active.errors[:base]).to eq([ "Active call cannot be deleted; cancel or close it first" ])
    end
    expect(calls.values_at("closed", "cancelled").map(&:destroy)).to all(be_destroyed)
    expect(described_class.where(id: calls.values.map(&:id)).pluck(:status)).to match_array(described_class::ACTIVE)
  end

  describe ".on_board" do
    it "lists active calls, critical first, then the longest wait (DSP-03)" do
      travel_to Time.zone.local(2026, 10, 1, 15, 45) do
        low = create(:alarm_call, alarm_type: :power_failure, received_at: 33.minutes.ago)
        old_critical = create(:alarm_call, alarm_type: :fire, received_at: 13.minutes.ago)
        new_critical = create(:alarm_call, alarm_type: :panic, received_at: 4.minutes.ago)
        high = create(:alarm_call, alarm_type: :intrusion, received_at: 25.minutes.ago)
        create(:alarm_call, received_at: 50.minutes.ago).update_column(:status, described_class.statuses[:closed])

        expect(described_class.on_board).to eq([ old_critical, new_critical, high, low ])
      end
    end
  end

  describe "#waiting_minutes" do
    it "counts whole minutes since the call was received" do
      travel_to Time.zone.local(2026, 10, 1, 15, 45, 30) do
        expect(build(:alarm_call, received_at: Time.zone.local(2026, 10, 1, 15, 32)).waiting_minutes).to eq(13)
      end
    end
  end

  # #199: a call that waits for a car longer than the administrator's minutes.
  describe "#wait_level" do
    let(:setting) { Setting.current.tap { |one| one.update!(warn_minutes: 5, overdue_minutes: 10) } }

    def waited(minutes) = travel_to(minutes.minutes.ago - 1.second) { create(:alarm_call) }

    it "warns of a wait from the first value on, and calls it overdue from the second", :aggregate_failures do
      expect([ 4, 5, 9, 10, 125 ].map { |minutes| waited(minutes).wait_level(setting) })
        .to eq([ "none", "warning", "warning", "overdue", "overdue" ])
    end

    it "marks no call that has its car" do
      call = waited(12)
      CallStep.new(call, create(:user)).dispatch(create(:patrol_car))

      expect(call.reload.wait_level(setting)).to be_nil
    end
  end

  describe "#handling_minutes (2.10)" do
    let(:received_at) { Time.zone.local(2026, 10, 1, 9, 0) }

    it "counts whole minutes from receipt to closing or cancellation" do
      expect(build(:alarm_call, received_at:, closed_at: received_at + 42.minutes + 50.seconds).handling_minutes).to eq(42)
    end

    it "counts an active call until now" do
      travel_to(received_at + 25.minutes + 10.seconds) do
        expect(build(:alarm_call, received_at:).handling_minutes).to eq(25)
      end
    end
  end
end
