require "rails_helper"
require "csv"

# EXP-01 ... EXP-04: the call-outs of partners for the accountant and for
# comparing with a partner. As in the test of the exchange, the database
# holds both installations: "one" is the principal's record of the
# contractor, "two" the contractor's record of the principal.
RSpec.describe "The call-outs of partners (EXP-01 ... EXP-04)" do
  include_context "without the seeded records"

  let(:dispatcher) { create(:user, locale: "en") }
  let(:one) { create(:partner, name: "Demo Security Two") }
  let(:two) { create(:partner, name: "Demo Security One", accepts_calls: true) }
  let(:now) { Time.zone.local(2026, 12, 8, 16, 40) }
  let(:site) do
    create(:guarded_site, name: "Demo Shop 14", address: create(:address, full_address: "Tērbatas iela 14, Rīga, LV-1011"))
  end

  def page = response.parsed_body

  def handed(status, partner: one, received: now - 1.hour, **attributes)
    call = create(:alarm_call, guarded_site: site, received_at: received)
    create(:handover, call:, partner:, status:, offered_at: received + 2.minutes, **attributes)
  end

  def taken(status, **attributes)
    call = Call.create!(type: "AlarmCall", origin: :partner, alarm_type: :intrusion, priority: :high, latitude: 56.95,
                        longitude: 24.12, received_at: now - 3.hours,
                        site_copy: { "address_text" => "Rīgas iela 22, Ķekava, LV-2123", "number" => "00020417", "name" => "Demo Warehouse 2" })
    create(:handover, call:, partner: two, direction: :received, status:, offered_at: now - 3.hours, **attributes)
  end

  before do
    travel_to now
    sign_in_as(dispatcher)
    handed(:completed, accepted_at: now - 55.minutes, arrived_at: now - 44.minutes, completed_at: now - 20.minutes)
    handed(:recalled, ended_at: now - 50.minutes, reason: "=HYPERLINK(\"http://example.test\")")
    handed(:rejected, ended_at: now - 50.minutes, reason: "No free car in Rīga")
    handed(:offered)
    taken(:completed, arrived_at: now - 170.minutes, completed_at: now - 150.minutes)
    handed(:completed, received: now - 40.days, arrived_at: now - 40.days + 10.minutes)
  end

  describe "the view (EXP-01)" do
    it "lists a row a handover of the period with its result, and the totals by result", :aggregate_failures do
      get call_outs_path
      rows = page.css(".call-outs tbody tr").map { |row| row.css("td").map { |cell| cell.text.squish } }

      expect(page.at_css(".call-outs-totals").text.squish).to eq("5 call-outs: 2 carried out, 1 recalled, 1 not made, 1 in progress")
      expect(rows.length).to eq(5)
      expect(rows.last).to eq([ taken_number, "00020417 Demo Warehouse 2, Ķekava", "Demo Security One", "Taken", "08.12 13:40",
                                "13:50", "10", "Carried out" ])
      expect(rows.first.values_at(1, 3, 7)).to eq([ "#{site.number} Demo Shop 14, Rīga", "Handed over", "In progress" ])
    end

    it "keeps to the partner, the direction and the result chosen", :aggregate_failures do
      get call_outs_path(partner_id: one.id, direction: "sent", result: "not_made")

      expect(page.css(".call-outs tbody tr").length).to eq(1)
      expect(page.at_css(".call-outs-totals").text.squish).to eq("1 call-out: 1 not made")
    end

    it "says when nothing matches, without totals or a file to download", :aggregate_failures do
      get call_outs_path(result: "recalled", partner_id: create(:partner).id)

      expect(page.at_css(".empty-list").text.squish).to eq("No call-outs of partners match the filters in this period.")
      expect(page.css(".call-outs-totals, a[href*='.csv']")).to be_empty
    end

    it "names the column of each cell, for the cards of a narrow window" do
      get call_outs_path

      expect(page.css(".call-outs tbody tr").first.css("td").map { |cell| cell["data-label"] })
        .to eq([ "Handover", "Site", "Partner", "Direction", "Received", "Arrived", "Min", "Result" ])
    end

    it "is a view of the screen of calls, which the crew does not see", :aggregate_failures do
      get calls_path
      expect(page.css(".views a").map { |link| link.text.squish }).to eq(%w[ List Summary Partners ])

      sign_in_as(create(:user, :crew))
      get call_outs_path
      expect(response).to redirect_to(crew_path)
    end
  end

  it "gives the same rows as a file a spreadsheet opens, where no value runs (EXP-02)", :aggregate_failures do
    get call_outs_path(format: :csv)
    text = response.body.dup.force_encoding("UTF-8")
    rows = CSV.parse(text.delete_prefix("﻿"), col_sep: ";", headers: true)

    expect(response.media_type).to eq("text/csv")
    expect(text).to start_with("﻿")
    expect(rows.length).to eq(5)
    expect(rows.map { |row| row["Result"] }.tally).to eq("Carried out" => 2, "Recalled" => 1, "Not made" => 1, "In progress" => 1)
    expect(rows.map { |row| row["Reason"] }).to include("'=HYPERLINK(\"http://example.test\")", "No free car in Rīga")
  end

  describe "the address of the API (EXP-03)" do
    it "gives the handovers a page at a time, with the totals of the view", :aggregate_failures do
      first = api_get(api_v1_handovers_path, user: dispatcher, params: { limit: 3 })
      rest = api_get(api_v1_handovers_path, user: dispatcher, params: { limit: 3, after: first["next"] })

      expect(first["handovers"].length).to eq(3)
      expect([ rest["handovers"].length, rest["next"] ]).to eq([ 2, nil ])
      expect((first["handovers"] + rest["handovers"]).map { |handover| handover["result"] }.tally)
        .to eq("carried_out" => 2, "recalled" => 1, "not_made" => 1, nil => 1)
    end

    it "refuses the key of an external system" do
      get api_v1_handovers_path, headers: { "Authorization" => "Bearer #{create(:external_system).issue_api_key}" }

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "comparing with the partner (EXP-04)" do
    # Here "two" holds only the contractor's records of the handovers of "one".
    before do
      Handover.where(partner: two).delete_all
      key_for_two, secret_for_two = two.issue_key
      key_for_one, secret_for_one = one.issue_key
      one.update!(outbound_key_given: key_for_two, outbound_secret_given: secret_for_two)
      two.update!(outbound_key_given: key_for_one, outbound_secret_given: secret_for_one)
      # The other installation answers as the address of EXP-04 does, to the
      # partner its key names.
      allow(Webhook).to receive(:get) do |url, headers|
        asked, = Partner.by_key(headers["Authorization"].delete_prefix("Bearer "))
        period = Rack::Utils.parse_query(URI(url).query).symbolize_keys
        [ 200, { handovers: CallOutList.new(period).listing(asked) }.to_json ]
      end
    end

    it "gives the partner of the key its handovers of the period, signed as the messages are", :aggregate_failures do
      handover = one.handovers.order(:id).first
      key, = one.issue_key
      headers = Webhook.headers(one.inbound_secret, "list_1", Time.current, "", key:)
      get exchange_handovers_path(from: "2026-12-08", to: "2026-12-08"), headers: headers

      expect(response.parsed_body["handovers"].pluck("number")).to include(handover.number)
      get exchange_handovers_path(from: "2026-12-08", to: "2026-12-08"), headers: headers.merge("Authorization" => "Bearer wrong")
      expect(response).to have_http_status(:unauthorized)
    end

    # The contractor's own record of each handover of "one", with the same
    # number, and one handover only the contractor has.
    def mirror(changes = {})
      one.handovers.each do |handover|
        copy = create(:handover, number: handover.number, call: handover.call, partner: two, direction: :received,
                                 status: handover.status, offered_at: handover.offered_at, arrived_at: handover.arrived_at)
        copy.update!(changes[handover.status] || {})
      end
    end

    it "marks a result that differs, on both installations, and the handovers absent on one side", :aggregate_failures do
      mirror("completed" => { result: :recalled })
      lonely = create(:handover, partner: two, direction: :received, offered_at: now - 30.minutes)
      get call_outs_path(partner_id: one.id, compare: 1)
      marks = page.css(".call-outs tbody tr.differs").map { |row| row.at_css(".difference").text.squish }

      expect(marks).to eq([ "Partner: recalled" ])
      expect(page.at_css(".only-at-partner").text).to include(lonely.number.first(8))

      get call_outs_path(partner_id: two.id, compare: 1)
      expect(page.css(".call-outs tbody tr.differs .difference").map { |mark| mark.text.squish })
        .to include("Partner: carried out", "The partner has no such handover")
    end

    it "says when every row agrees, and when the partner does not answer", :aggregate_failures do
      mirror
      get call_outs_path(partner_id: one.id, compare: 1)
      expect(page.at_css(".comparison").text.squish).to eq("All 4 call-outs agree with Demo Security Two.")

      allow(Webhook).to receive(:get).and_return(nil)
      get call_outs_path(partner_id: one.id, compare: 1)
      expect(page.at_css(".comparison").text.squish).to eq("Demo Security Two did not answer; nothing was compared.")
    end
  end

  def taken_number = two.handovers.sole.number.first(8)
end
