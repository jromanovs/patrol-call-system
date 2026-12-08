require "rails_helper"

RSpec.describe ExternalSystem do
  subject { build(:external_system) }

  it { is_expected.to validate_presence_of(:name) }
  it { is_expected.to validate_length_of(:name).is_at_least(2).is_at_most(100) }
  it { is_expected.to validate_uniqueness_of(:name).case_insensitive }

  it "is active when it is added (EXT-01)" do
    expect(described_class.new.active).to be(true)
  end

  describe "its key (EXT-01, BR-13)" do
    let(:system) { create(:external_system) }

    it "is shown once and kept only as its digest, with the time it was issued", :aggregate_failures do
      key = travel_to(Time.zone.local(2026, 12, 8, 10, 0)) { system.issue_api_key }

      expect(described_class.find_by_api_key(key)).to eq(system)
      expect(system.reload.api_key_digest).not_to include(key)
      expect(system.api_key_issued_at).to eq(Time.zone.local(2026, 12, 8, 10, 0))
    end

    it "stops working when a new one is issued" do
      old = system.issue_api_key
      system.issue_api_key

      expect(described_class.find_by_api_key(old)).to be_nil
    end

    it "is refused while the system is inactive, and works again when it is active" do
      key = system.issue_api_key
      system.update!(active: false)
      refused = described_class.find_by_api_key(key)
      system.update!(active: true)

      expect([ refused, described_class.find_by_api_key(key) ]).to eq([ nil, system ])
    end

    it "is never the key of a user, nor a user's key the key of a system", :aggregate_failures do
      user = create(:user)

      expect(User.find_by_api_key(system.issue_api_key)).to be_nil
      expect(described_class.find_by_api_key(user.issue_api_key)).to be_nil
    end
  end

  describe "deletion (BR-9)" do
    it "deletes a system without calls" do
      system = create(:external_system)

      expect { system.destroy }.to change(described_class, :count).by(-1)
    end

    it "keeps a system with calls and says why", :aggregate_failures do
      system = create(:external_system)
      create(:alarm_call, :from_system, external_system: system)

      expect(system.destroy).to be(false)
      expect(system.errors.full_messages).to eq([ "External system has 1 call and cannot be deleted; make it inactive instead" ])
    end
  end

  it "counts its calls of the last 7 days and tells the time of the last one (EXT-01)", :aggregate_failures do
    system = create(:external_system)
    travel_to(Time.zone.local(2026, 12, 8, 12, 0)) do
      [ 8.days.ago, 6.days.ago, 2.hours.ago ].each { |time| create(:alarm_call, :from_system, external_system: system, received_at: time) }

      expect(system.calls_in_week).to eq(2)
    end
  end
end
