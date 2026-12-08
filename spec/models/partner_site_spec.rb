require "rails_helper"

RSpec.describe PartnerSite do
  subject { build(:partner_site) }

  include_context "without the seeded records"


  it { is_expected.to validate_presence_of(:address_text) }
  it { is_expected.to validate_length_of(:site_ref).is_at_least(1).is_at_most(20) }
  it { is_expected.to validate_uniqueness_of(:site_ref).scoped_to(:partner_id) }

  describe ".prune (PRT-08, BR-32)" do
    it "deletes the sites of a partner inactive for longer than it keeps them, with their pictures", :aggregate_failures do
      gone = create(:partner, active: false, sites_kept_months: 2)
      gone.update_columns(inactive_since: Time.zone.local(2026, 9, 1))
      waits = create(:partner, active: false, sites_kept_months: 6)
      waits.update_columns(inactive_since: Time.zone.local(2026, 9, 1))
      kept = [ create(:partner_site, partner: waits), create(:partner_site) ]
      create(:site_file, guarded_site: nil, partner_site: create(:partner_site, partner: gone))

      travel_to(Time.zone.local(2026, 12, 8)) { described_class.prune }

      expect(described_class.all).to match_array(kept)
      expect(SiteFile.count).to eq(0)
    end
  end
end
