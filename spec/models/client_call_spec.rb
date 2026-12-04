require "rails_helper"

RSpec.describe ClientCall do
  subject { build(:client_call) }

  describe "validations" do
    it { is_expected.to validate_length_of(:caller_name).is_at_least(2).is_at_most(100) }
    it { is_expected.to allow_value("+37100000001", "+123456789012345").for(:caller_phone) }
    it { is_expected.not_to allow_value("12345", "+1234567", "+1234567890123456").for(:caller_phone) }
  end

  # #194: a refusal of the caller's phone names the form the field takes, as
  # its hint does, in every language of the pages.
  # #194: a phone is written down as the client dictates it, in groups.
  it "keeps a phone typed with spaces, hyphens and brackets as + and its digits", :aggregate_failures do
    record = build(:client_call, caller_phone: " +371 (20) 00-00\u00A000 ")

    expect(record).to be_valid
    expect(record.caller_phone).to eq("+37120000000")
  end

  it "names the form of the phone it refuses" do
    messages = %i[ en lv ru ].index_with do |locale|
      I18n.with_locale(locale) { build(:client_call, caller_phone: "+371 2000").tap(&:validate).errors.full_messages_for(:caller_phone) }
    end

    expect(messages).to eq(en: [ "Caller phone must be written as + and 8 to 15 digits, e.g. +37100000001" ],
                           lv: [ "Zvanītāja tālrunis jāraksta kā + un 8–15 cipari, piem., +37100000001" ],
                           ru: [ "Телефон звонившего нужно писать как + и от 8 до 15 цифр, напр., +37100000001" ])
  end

  it "is a call made by the client by phone" do
    expect(described_class.superclass).to eq(Call)
  end

  it "starts with Normal priority (BR-2) and keeps a chosen one (ADD-07)", :aggregate_failures do
    expect(create(:client_call).priority).to eq("normal")
    expect(create(:client_call, priority: :critical).priority).to eq("critical")
  end

  it "describes itself for the board" do
    call = build(:client_call, caller_name: "Example Person", caller_phone: "+37100000005")

    expect([ call.summary, call.detail ]).to eq([ "Client call", "Example Person, +37100000005" ])
  end
end
