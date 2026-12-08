require "rails_helper"

RSpec.describe Partner do
  subject { build(:partner) }

  include_context "without the seeded records"


  it { is_expected.to validate_presence_of(:name) }
  it { is_expected.to validate_length_of(:name).is_at_least(2).is_at_most(100) }
  it { is_expected.to validate_uniqueness_of(:name).case_insensitive }
  it { is_expected.to allow_value("40000000002").for(:registration_number) }
  it { is_expected.not_to allow_value("4000000000", "400000000021", "4000000000A", nil).for(:registration_number) }
  it { is_expected.to validate_uniqueness_of(:registration_number).ignoring_case_sensitivity }
  it { is_expected.to define_enum_for(:cooperation).with_values(site_list: 0, on_occurrence: 1) }

  it "takes the address of an installation as https, and http of this computer on a local one (PRT-02)", :aggregate_failures do
    expect(build(:partner, base_url: "https://two.example.test")).to be_valid
    expect(build(:partner, base_url: "http://127.0.0.1:3001")).to be_valid
    expect(build(:partner, base_url: "http://two.example.test").tap(&:validate).errors.full_messages)
      .to eq([ "Address of its installation must begin with https:// and name a host, up to 500 characters" ])
  end

  it "is added with every rule off, taking no calls, by occurrence (PRT-01)" do
    expect(described_class.new).to have_attributes(cooperation: "on_occurrence", accepts_calls: false, shared_fields: [],
                                                   returned_fields: [], cities: [], requires_arrival_position: false,
                                                   requires_photo: false, sites_kept_months: 0, active: true)
  end

  it "takes only the values of its rules and periods within their bounds (PRT-03, PRT-04)", :aggregate_failures do
    expect(build(:partner, shared_fields: %w[ site_name colour ], returned_fields: %w[ photos ])).not_to be_valid
    expect(build(:partner, shared_fields: %w[ site_name site_files ], returned_fields: %w[ photos track ])).to be_valid
    expect(build(:partner, accept_minutes: 0)).not_to be_valid
    expect(build(:partner, completion_minutes: 1441)).not_to be_valid
    expect(build(:partner, sites_kept_months: 121)).not_to be_valid
    expect(build(:partner, cities: [ " Rīga ", "", "Jūrmala" ]).tap(&:validate).cities).to eq(%w[ Rīga Jūrmala ])
  end

  describe "keys (PRT-05, PRT-06)" do
    let(:partner) { create(:partner) }

    it "issues our key and signing secret for the partner, the key kept only as its digest", :aggregate_failures do
      key, secret = partner.issue_key

      expect(described_class.by_key(key)).to eq([ partner, :current ])
      expect(secret).to eq(partner.inbound_secret).and(match(/\Awhsec_/))
      expect(partner.reload.inbound_key_digest).not_to include(key)
    end

    it "keeps the key and secret replaced valid until the partner's first message with the new ones", :aggregate_failures do
      old_key, old_secret = partner.issue_key
      new_key, = partner.issue_key

      expect(described_class.by_key(old_key)).to eq([ partner, :previous ])
      expect(partner.inbound_secret(:previous)).to eq(old_secret)
      partner.taken_with(:current)
      expect(described_class.by_key(old_key)).to be_nil
      expect(described_class.by_key(new_key)).to eq([ partner, :current ])
    end

    it "refuses the key of an inactive partner" do
      key, = partner.issue_key
      partner.update!(active: false)

      expect(described_class.by_key(key)).to be_nil
    end

    it "keeps the key and secret the partner gave so that they are read back, and not in the clear", :aggregate_failures do
      partner.update!(outbound_key_given: "pcs_TheirKeyForUs1234567890", outbound_secret_given: "whsec_#{Base64.strict_encode64('s' * 32)}")
      row = described_class.where(id: partner.id).pick(*described_class.column_names).join(" ")

      expect([ partner.reload.outbound_key, partner.outbound_secret ])
        .to eq([ "pcs_TheirKeyForUs1234567890", "whsec_#{Base64.strict_encode64('s' * 32)}" ])
      expect(row).not_to include("TheirKeyForUs")
      expect(partner.outbound_entered_at).to be_present
    end

    it "keeps the key it has when the field comes empty, and refuses a secret that is no whsec_ secret", :aggregate_failures do
      partner = create(:partner, :ready)
      key = partner.outbound_key
      partner.update!(outbound_key_given: "", outbound_secret_given: "")
      expect(partner.reload.outbound_key).to eq(key)
      expect(partner.update(outbound_secret_given: "secret").then { partner.errors.full_messages })
        .to eq([ "Signing secret from the partner must be whsec_ and Base64 of 24 bytes or more" ])
    end
  end

  describe "rules that do not meet (PRT-09)" do
    it "tells what one side requires and the other does not return, both ways", :aggregate_failures do
      partner = build(:partner, requires_photo: true, requires_arrival_position: true, returned_fields: %w[ photos ],
                                their_rules: { "returned_fields" => %w[ crew_note ], "requires_arrival_position" => true,
                                               "requires_photo" => true })

      expect(partner.mismatches).to eq([ "We require the position at arrival; its rules return no positions",
                                         "We require a photo; its rules return no photos",
                                         "It requires the position at arrival; our rules return no positions" ])
      expect(build(:partner, requires_photo: true).mismatches).to eq([])
    end
  end

  it "keeps when it was made inactive, and forgets it when it is active again (PRT-08)", :aggregate_failures do
    partner = create(:partner)
    travel_to(Time.zone.local(2026, 12, 8, 10, 0)) { partner.update!(active: false) }
    expect(partner.inactive_since).to eq(Time.zone.local(2026, 12, 8, 10, 0))
    partner.update!(active: true)
    expect(partner.inactive_since).to be_nil
  end

  describe "deletion (BR-9)" do
    it "deletes a partner that exchanged nothing" do
      partner = create(:partner)

      expect { partner.destroy }.to change(described_class, :count).by(-1)
    end

    it "keeps a partner with sites on its list, sites it gave or a record of the exchange", :aggregate_failures do
      [ ->(partner) { create(:site_share, partner:) }, ->(partner) { create(:partner_site, partner:) },
        ->(partner) { create(:exchange_record, external_system: nil, partner:) } ].each do |exchanged|
        partner = create(:partner).tap { |each| exchanged.call(each) }
        expect(partner.destroy).to be(false)
        expect(partner.errors.full_messages).to eq([ "Partner has exchanged with us and cannot be deleted; make it inactive instead" ])
      end
    end
  end
end
