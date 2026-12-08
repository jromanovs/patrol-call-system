require "rails_helper"

RSpec.describe "Record of the exchange (EVT-06)" do
  include_context "without the seeded records"

  let(:administrator) { create(:user, :administrator, locale: "en") }
  let(:monitor) { create(:external_system, name: "Demo Monitor") }
  let(:accounting) { create(:external_system, name: "Accounting software") }

  def rows = response.parsed_body.css("table.data-table tbody tr").map { |row| row.css("td").map { |cell| cell.text.squish } }

  context "when signed in as the administrator" do
    before { sign_in_as(administrator) }

    it "is opened from the page of external systems" do
      get external_systems_path

      expect(response.parsed_body.at_css("main a[href='#{exchange_records_path}']").text.squish).to eq("Record of the exchange")
    end

    it "lists the requests newest first, with the time, the system, the way, what, of what and the answer",
       :aggregate_failures do
      create(:exchange_record, external_system: monitor, at: Time.zone.local(2026, 12, 8, 16, 21, 4),
                               reference: "call 4131, alarm A-2026-000417")
      create(:exchange_record, external_system: monitor, direction: :sent, kind: "call.dispatched", status: 500,
                               at: Time.zone.local(2026, 12, 7, 16, 21, 0), reference: "event 877, call 4127")
      create(:outbound_event, external_system: monitor, kind: "call.dispatched", attempts: 11, failed_at: Time.current)
      create(:exchange_record, external_system: accounting, direction: :sent, kind: "call.closed", status: nil,
                               at: Time.zone.local(2026, 12, 8, 9, 0))
      get exchange_records_path(from: "2026-12-01", to: "2026-12-08")

      expect(rows).to eq([ [ "08.12.2026 16:21:04", "Demo Monitor", "Received", "POST /api/v1/calls", "call 4131, alarm A-2026-000417", "201" ],
                           [ "08.12.2026 09:00:00", "Accounting software", "Sent", "call.closed", "-", "Failed No answer" ],
                           [ "07.12.2026 16:21:00", "Demo Monitor", "Sent", "call.dispatched", "event 877, call 4127", "Failed 500" ] ])
      expect(response.parsed_body.css("tbody .status-label").map { |label| label.text.squish }).to eq(%w[ Failed Failed ])
    end

    it "labels a request of a system that was refused as refused, not failed" do
      create(:exchange_record, external_system: monitor, kind: "GET /api/v1/sites", status: 403)
      get exchange_records_path

      expect(rows.first.last).to eq("Refused 403")
    end

    it "narrows the list by system, period and answer", :aggregate_failures do
      create(:exchange_record, external_system: monitor, at: Time.zone.local(2026, 12, 8, 10, 0))
      create(:exchange_record, external_system: monitor, status: 500, direction: :sent, kind: "call.created",
                               at: Time.zone.local(2026, 12, 6, 10, 0))
      create(:exchange_record, external_system: accounting, at: Time.zone.local(2026, 12, 8, 11, 0))

      get exchange_records_path(system: monitor.id)
      expect(rows.map(&:second)).to eq([ "Demo Monitor", "Demo Monitor" ])
      get exchange_records_path(from: "2026-12-08", to: "2026-12-08")
      expect(rows.map(&:first)).to eq([ "08.12.2026 11:00:00", "08.12.2026 10:00:00" ])
      get exchange_records_path(answer: "failed")
      expect(rows.map(&:first)).to eq([ "06.12.2026 10:00:00" ])
    end

    it "shows 50 rows a page, with the way to the older ones", :aggregate_failures do
      travel_to(Time.zone.local(2026, 12, 8, 12, 0)) do
        Array.new(51) { |minute| create(:exchange_record, external_system: monitor, at: minute.minutes.ago) }
      end

      get exchange_records_path
      expect(rows.size).to eq(50)
      expect(response.parsed_body.at_css(".list-summary .count").text.squish).to eq("Rows 1 to 50 of 51")
      get exchange_records_path(page: 2)
      expect(rows.map(&:first)).to eq([ "08.12.2026 11:10:00" ])
    end

    it "says when nothing was exchanged" do
      get exchange_records_path

      expect(response.parsed_body.at_css(".empty-list").text.squish).to eq("No request yet.")
    end
  end

  it "is the administrator's only" do
    sign_in_as(create(:user, :supervisor))
    get exchange_records_path

    expect(flash[:alert]).to eq("Not allowed for your role")
  end
end
