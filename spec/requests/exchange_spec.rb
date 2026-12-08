require "rails_helper"

# PRT-05 ... PRT-09, EVT-04: two installations as partners of each other. The
# test database holds both: "one" is our installation's record of the other,
# "two" the other's record of us; a message one sends reaches two at the
# address of the exchange of this application.
RSpec.describe "The exchange between two installations" do
  include_context "without the seeded records"

  let(:one) { create(:partner, name: "Demo Security Two", cooperation: :site_list) }
  let(:two) { create(:partner, name: "Demo Security One", cooperation: :site_list) }
  let(:site) do
    create(:guarded_site, name: "Demo Shop 14", access_notes: "Back door from the yard", keyholder_phone: "+37100000077",
                          client_name: "Sample Retail Ltd", address: create(:address, full_address: "Tērbatas iela 14, Rīga, LV-1011"))
  end
  let(:sent) { [] }

  before do
    Api::ExchangeController::COUNTS.clear
    key_for_two, secret_for_two = two.issue_key
    key_for_one, secret_for_one = one.issue_key
    one.update!(outbound_key_given: key_for_two, outbound_secret_given: secret_for_two)
    two.update!(outbound_key_given: key_for_one, outbound_secret_given: secret_for_one)
    allow(Webhook).to receive(:post) do |url, headers, body|
      sent << url
      post "/exchange/v1/messages", params: body, headers: headers
      response.status
    end
  end

  def share(fields) = perform_enqueued_jobs(only: OutboundEventJob) do
    one.update!(shared_fields: fields)
    SiteShare.create!(partner: one, guarded_site: site)
  end

  def given = two.partner_sites.find_by!(site_ref: site.number)

  it "sends a site of the list to the partner's address, which holds it with exactly the fields ticked (PRT-07, BR-27)",
     :aggregate_failures do
    share(%w[ site_name access_notes ])

    expect(sent.last).to eq("https://two.example.test/exchange/v1/messages")
    expect(given).to have_attributes(address_text: "Tērbatas iela 14, Rīga, LV-1011", active: true,
                                     latitude: site.address.latitude, longitude: site.address.longitude)
    expect(given.details).to eq("name" => "Demo Shop 14", "site_type" => site.site_type, "access_notes" => "Back door from the yard")
  end

  it "gives the number of the site to the partner's people only when it is ticked, and matches the site by it always",
     :aggregate_failures do
    share(%w[ access_notes ])
    expect([ given.site_ref, given.details.key?("number") ]).to eq([ site.number, false ])

    perform_enqueued_jobs(only: OutboundEventJob) { one.update!(shared_fields: %w[ access_notes site_number ]) }
    expect(given.reload.details).to include("number" => site.number)
  end

  it "follows a change of the site, and of a picture when pictures are given, without a call", :aggregate_failures do
    share(%w[ keyholder_phone site_files ])
    perform_enqueued_jobs(only: OutboundEventJob) do
      site.update!(keyholder_phone: "+37100000078")
      create(:site_file, guarded_site: site, caption: "Entrance from the yard")
    end

    expect(given.details).to eq("keyholder_phone" => "+37100000078")
    expect(given.site_files.map(&:caption)).to eq([ "Entrance from the yard" ])
    expect(given.site_files.sole.file.download).to eq(SiteFile.find_by!(guarded_site: site).file.download)
  end

  it "makes a site taken off the list inactive there" do
    share(%w[ site_name ])
    perform_enqueued_jobs(only: OutboundEventJob) { SiteShare.find_by!(partner: one, guarded_site: site).destroy! }

    expect(given.active).to be(false)
  end

  it "sends the changed rules to the partner, which shows where they do not meet (PRT-04, PRT-09)", :aggregate_failures do
    perform_enqueued_jobs(only: OutboundEventJob) { one.update!(requires_photo: true, accepts_calls: true) }

    expect(two.reload.their_rules).to include("requires_photo" => true, "accepts_calls" => true, "returned_fields" => [])
    expect(two.mismatches).to eq([ "It requires a photo; our rules return no photos" ])
  end

  describe "a message refused (PRT-05)" do
    def message(key:, secret:, id: "evt_1", time: Time.current, body: { type: "partner.rules", timestamp: Time.current.iso8601,
                                                                        data: { accepts_calls: true } }.to_json)
      post "/exchange/v1/messages", params: body,
                                    headers: Webhook.headers(secret, id, time, body).merge("Authorization" => "Bearer #{key}")
    end

    it "answers 401 to a wrong signature, and records it", :aggregate_failures do
      message(key: one.outbound_key, secret: "whsec_#{Base64.strict_encode64('x' * 32)}")

      expect(response).to have_http_status(:unauthorized)
      expect(two.exchange_records.sole).to have_attributes(direction: "received", status: 401, kind: "POST /exchange/v1/messages")
      expect(two.reload.their_rules).to eq({})
    end

    it "answers 401 to a message older than 5 minutes, and to a key nobody has", :aggregate_failures do
      message(key: one.outbound_key, secret: one.outbound_secret, time: 6.minutes.ago)
      expect(response).to have_http_status(:unauthorized)
      message(key: "pcs_unknown", secret: one.outbound_secret)
      expect(response).to have_http_status(:unauthorized)
      expect(ExchangeRecord.count).to eq(1)
    end

    it "takes the same message once: the second gets 200 and does nothing (EVT-04)", :aggregate_failures do
      message(key: one.outbound_key, secret: one.outbound_secret, id: "evt_7")
      two.update_columns(their_rules: {})
      message(key: one.outbound_key, secret: one.outbound_secret, id: "evt_7")

      expect(response).to have_http_status(:ok)
      expect(two.reload.their_rules).to eq({})
    end

    it "takes nothing from an inactive partner" do
      two.update!(active: false)
      message(key: one.outbound_key, secret: one.outbound_secret)

      expect(response).to have_http_status(:unauthorized)
    end

    it "answers 429 to the 61st message within a minute" do
      statuses = travel_to(Time.zone.local(2026, 12, 8, 10, 0)) do
        Array.new(61) { |number| message(key: one.outbound_key, secret: one.outbound_secret, id: "evt_#{number}").then { response.status } }
      end

      expect(statuses.tally).to eq(200 => 60, 429 => 1)
    end
  end

  it "takes the old key until the first message with a new one, then refuses it (PRT-06)", :aggregate_failures do
    old_key, old_secret = one.outbound_key, one.outbound_secret
    new_key, new_secret = two.issue_key
    rules = ->(key, secret, id) do
      body = { type: "partner.rules", timestamp: Time.current.iso8601, data: {} }.to_json
      post "/exchange/v1/messages", params: body, headers: Webhook.headers(secret, id, Time.current, body).merge("Authorization" => "Bearer #{key}")
      response.status
    end

    expect([ rules.call(old_key, old_secret, "evt_a"), rules.call(new_key, new_secret, "evt_b"), rules.call(old_key, old_secret, "evt_c") ])
      .to eq([ 200, 200, 401 ])
  end
end
