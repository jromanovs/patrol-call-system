require "rails_helper"

RSpec.describe Handover do
  include_context "without the seeded records"

  # 2.10: the transitions of the life of a handover; every other is refused.
  let(:allowed) do
    { "offered" => %w[ accepted rejected withdrawn failed ], "accepted" => %w[ rejected withdrawn recalled on_scene ],
      "on_scene" => %w[ completed ] }
  end

  it { is_expected.to define_enum_for(:direction).with_values(sent: 0, received: 1) }

  it "moves only along the life of a handover, and refuses every other transition", :aggregate_failures do
    statuses = described_class.statuses.keys
    statuses.product(statuses).reject { |from, to| from == to }.each do |from, to|
      handover = create(:handover).tap { |each| each.update_columns(status: described_class.statuses[from]) }
      expect(handover.update(status: to)).to be(allowed.fetch(from, []).include?(to)), "#{from} -> #{to}"
    end
  end

  it "has a number of its own, the same for both installations" do
    numbers = create_list(:handover, 2).map(&:number)

    expect(numbers).to all(match(/\A[0-9a-f-]{36}\z/)).and(satisfy { |both| both.uniq.size == 2 })
  end

  describe "withdrawal (BR-28)" do
    let(:handover) { create(:handover) }

    it "is withdrawn before the contractor sent a car, recalled after, and refused once its crew arrived", :aggregate_failures do
      expect(handover.withdrawal).to eq("withdrawn")
      handover.update!(status: :accepted, dispatched_at: Time.current)
      expect(handover.withdrawal).to eq("recalled")
      handover.update!(status: :on_scene, arrived_at: Time.current)
      expect(handover.withdrawal).to be_nil
      expect { handover.withdraw!("Client called back") }
        .to raise_error(Handover::Refused, "The crew is on site: the call-out cannot be withdrawn")
    end
  end

  it "is live while it can still be carried out" do
    live = %w[ offered accepted on_scene ].map { |status| build(:handover, status:) }
    over = %w[ rejected withdrawn recalled completed failed ].map { |status| build(:handover, status:) }

    expect([ live.map(&:live?).uniq, over.map(&:live?).uniq ]).to eq([ [ true ], [ false ] ])
  end

  describe "#overdue (HND-12, BR-30)" do
    let(:partner) { create(:partner, accept_minutes: 5, arrival_minutes: 20, completion_minutes: 60) }
    let(:now) { Time.zone.local(2026, 12, 8, 16, 0) }

    def handover(**attributes) = build(:handover, partner:, offered_at: now - 6.minutes, **attributes)

    it "names the period that has passed, counted from the step before it", :aggregate_failures do
      expect(handover.overdue(now)).to eq("Not accepted in 5 min")
      expect(handover(status: :accepted, accepted_at: now - 21.minutes).overdue(now)).to eq("Not arrived in 20 min")
      expect(handover(status: :on_scene, accepted_at: now - 80.minutes, arrived_at: now - 61.minutes).overdue(now))
        .to eq("Not completed in 60 min")
    end

    it "names none within the period, without a period, for a handover that has ended or one taken from a partner",
       :aggregate_failures do
      expect(handover(offered_at: now - 4.minutes).overdue(now)).to be_nil
      partner.accept_minutes = nil
      expect(handover.overdue(now)).to be_nil
      partner.accept_minutes = 5
      expect(handover(status: :withdrawn).overdue(now)).to be_nil
      expect(handover(direction: :received).overdue(now)).to be_nil
    end
  end
end
