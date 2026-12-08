require "rails_helper"

RSpec.describe GuardedSite do
  subject { build(:guarded_site) }

  describe "validations" do
    it { is_expected.to validate_presence_of(:contract_number) }
    it { is_expected.to validate_uniqueness_of(:contract_number).case_insensitive }
    it { is_expected.to allow_value("C-00042").for(:contract_number) }
    it { is_expected.not_to allow_value("C-0042", "X-00042", "C-000420").for(:contract_number) }

    # #245: the refusal names the format, as the hint of the field does.
    it "names the format of a contract number it refuses, in English, Latvian and Russian" do
      site = build(:guarded_site, contract_number: "C-42")
      words = %w[ en lv ru ].map { |locale| I18n.with_locale(locale) { site.tap(&:validate).errors.full_messages_for(:contract_number) } }

      expect(words).to eq([ [ "Contract number must be written as C and 5 digits, e.g. C-00042" ],
                            [ "Līguma numurs jāraksta kā C un 5 cipari, piem., C-00042" ],
                            [ "Номер договора нужно писать как латинская C, дефис и 5 цифр, напр., C-00042" ] ])
    end

    it { is_expected.to validate_length_of(:name).is_at_least(2).is_at_most(100) }
    it { is_expected.to validate_length_of(:client_name).is_at_least(2).is_at_most(100) }
    it { is_expected.to belong_to(:address) }
    it { is_expected.to define_enum_for(:site_type).with_values(apartment: 0, house: 1, office: 2, shop: 3, warehouse: 4) }
    it { is_expected.to define_enum_for(:district).with_values(centre: 0, north: 1, south: 2, east: 3, west: 4) }
    it { is_expected.to define_enum_for(:contract_status).with_values(active: 0, suspended: 1) }
    it { is_expected.to allow_value("+37100000001", "+123456789012345").for(:keyholder_phone) }
    it { is_expected.not_to allow_value("37100000001", "+1234567", "+1234567890123456").for(:keyholder_phone) }
    it { is_expected.to validate_presence_of(:contract_start_date) }
    it { is_expected.to validate_length_of(:access_notes).is_at_most(500) }
  end

  describe "number in the monitoring software (EXT-02)" do
    it "is optional, and an empty one is none", :aggregate_failures do
      site = create(:guarded_site, site_ref: "  ")

      expect(site.site_ref).to be_nil
      expect(create(:guarded_site, site_ref: nil)).to be_valid
    end

    it { is_expected.to validate_length_of(:site_ref).is_at_most(20) }

    it "is kept without the spaces typed around it" do
      expect(create(:guarded_site, site_ref: " 88-0417 ").site_ref).to eq("88-0417")
    end

    it "is refused when another site has it in any letter case, naming that site", :aggregate_failures do
      create(:guarded_site, name: "Demo Office 9", site_ref: "ab-0417")
      site = build(:guarded_site, site_ref: "AB-0417")

      expect(site).not_to be_valid
      expect(site.errors.full_messages_for(:site_ref)).to eq([ "Number in the monitoring software is taken by Demo Office 9" ])
    end

    it "finds its site in any letter case, and none for an empty number", :aggregate_failures do
      site = create(:guarded_site, site_ref: "ab-0417")
      create(:guarded_site, site_ref: nil)

      expect(described_class.find_by_ref("AB-0417")).to eq(site)
      expect([ described_class.find_by_ref(""), described_class.find_by_ref(nil), described_class.find_by_ref([ "x" ]) ])
        .to eq([ nil, nil, nil ])
    end

    it "is held unique by the database too" do
      create(:guarded_site, site_ref: "ab-0417")
      site = create(:guarded_site)

      expect { described_class.where(id: site.id).update_all(site_ref: "AB-0417") }.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end

  # #194: a refusal of the keyholder's phone names the form the field takes,
  # as its hint does, in every language of the pages.
  # #194: a phone is written down as the client dictates it, in groups.
  it "keeps a phone typed with spaces, hyphens and brackets as + and its digits", :aggregate_failures do
    record = build(:guarded_site, keyholder_phone: " +371 (20) 00-00\u00A000 ")

    expect(record).to be_valid
    expect(record.keyholder_phone).to eq("+37120000000")
  end

  it "names the form of the phone it refuses" do
    messages = %i[ en lv ru ].index_with do |locale|
      I18n.with_locale(locale) { build(:guarded_site, keyholder_phone: "+371 2000").tap(&:validate).errors.full_messages_for(:keyholder_phone) }
    end

    expect(messages).to eq(en: [ "Keyholder phone must be written as + and 8 to 15 digits, e.g. +37100000001" ],
                           lv: [ "Atslēgu turētāja tālrunis jāraksta kā + un 8–15 cipari, piem., +37100000001" ],
                           ru: [ "Телефон ответственного лица нужно писать как + и от 8 до 15 цифр, напр., +37100000001" ])
  end

  it { is_expected.to have_many(:calls).dependent(:restrict_with_error) }

  it "starts with an active contract" do
    expect(described_class.new.contract_status).to eq("active")
  end

  it "refuses a date that is not on the calendar" do
    site = build(:guarded_site, contract_start_date: "2026-02-31")

    expect(site).not_to be_valid
  end

  it "accepts only an address the register marks existing (BR-11)" do
    site = build(:guarded_site, address: build(:address, status: :deleted))

    expect(site).not_to be_valid
    expect(site.errors[:address]).to include("is not an existing address in the register")
  end

  it "keeps its address when the register later marks it deleted (BR-12)" do
    site = create(:guarded_site)
    site.address.update!(status: :deleted)

    expect(site.reload).to be_valid
  end
end
