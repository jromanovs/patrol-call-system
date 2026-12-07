require "rails_helper"

# #183: a supervisor lands on the summary of the last 7 days; the summary says
# what is going on now, steps between periods, and tells who may delete calls
# how many are older than they are kept for.
RSpec.describe "The summary of a supervisor" do
  include_context "without the seeded records"

  include AltchaHelpers

  let(:password) { "correct-horse-battery" }
  let(:now) { Time.zone.local(2026, 12, 6, 12, 0) }

  before { travel_to(now) }

  def signed_in(role)
    user = create(:user, *([ role ] unless role == :dispatcher), password:)
    post session_path, params: { email_address: user.email_address, password:, altcha: altcha_payload }
    user
  end

  def summary(**params)
    get calls_path, params: { view: "summary", **params }
    response.parsed_body
  end

  def now_line(body) = body.css(".now a").to_h { |part| [ part.text.squish, part["href"] ] }

  it "opens the summary of 7 days for a supervisor after signing in, the board for the others", :aggregate_failures do
    signed_in(:supervisor)
    expect(response).to redirect_to(calls_path(view: "summary", period: "7"))

    signed_in(:dispatcher)
    expect(response).to redirect_to(root_path)
    signed_in(:administrator)
    expect(response).to redirect_to(root_path)
  end

  describe "the line Now" do
    before do
      sign_in_as(create(:user, :supervisor))
      free = create(:patrol_car)
      create(:patrol_car).update_column(:status, PatrolCar.statuses[:out_of_service])
      busy = create(:patrol_car)
      create(:alarm_call)
      sent = create(:alarm_call)
      CallStep.new(sent, create(:user)).dispatch(busy)
      CallStep.new(sent.reload, create(:user)).arrive
      sent.update_columns(reported_at: now, reported_outcome: Call.reported_outcomes[:false_alarm])
      create(:alarm_call).update_columns(status: Call.statuses[:closed])
      free
    end

    it "tells the open calls, those that wait, the free cars of those in service, the cars out of service and the reports",
       :aggregate_failures do
      expect(now_line(summary)).to eq(
        "2 open calls" => calls_path(status: "open"),
        "1 waits for a car" => calls_path(status: "pending"),
        "1 of 2 cars in service free" => patrol_cars_path(status: "available"),
        "1 car out of service" => patrol_cars_path(status: "out_of_service"),
        "1 report waits for closing" => root_path
      )
    end

    it "does not follow the filter, and follows the board without a reload", :aggregate_failures do
      body = summary(status: "closed", period: "today")

      expect(now_line(body).keys.first).to eq("2 open calls")
      expect(body.at_css("turbo-cable-stream-source")["signed-stream-name"]).to be_present
      expect(body.at_css("meta[name='turbo-refresh-method']")["content"]).to eq("morph")
    end
  end

  describe "the step between periods" do
    before { sign_in_as(create(:user)) }

    it "goes to the 7 days before, and after only up to today", :aggregate_failures do
      body = summary(period: "7")

      expect(body.at_css(".period-step a")["href"]).to eq(calls_path(view: "summary", from: "2026-11-23", to: "2026-11-29"))
      expect(body.at_css(".period-step [aria-disabled=true]").text.squish).to eq("7 days after")

      body = summary(from: "2026-11-23", to: "2026-11-29")
      expect(body.css(".period-step a").map { |link| [ link.text.squish, link["href"] ] }).to eq([
        [ "7 days before", calls_path(view: "summary", from: "2026-11-16", to: "2026-11-22") ],
        [ "7 days after", calls_path(view: "summary", from: "2026-11-30", to: "2026-12-06") ]
      ])
    end
  end

  describe "the calls older than they are kept for" do
    def old_call = create(:alarm_call, received_at: 25.months.ago).tap { |call| call.update_columns(status: Call.statuses[:closed]) }

    it "are told to who may delete calls, with the way to their deletion", :aggregate_failures do
      old_call
      sign_in_as(create(:user, :supervisor))
      keep = summary.at_css(".keep-old")

      expect(keep.text.squish).to eq("1 call is older than the 24 months it is kept for. Delete old calls")
      expect(keep.at_css("a")["href"]).to eq(new_call_cleanup_path)
    end

    it "are not told when there are none, nor to a dispatcher", :aggregate_failures do
      sign_in_as(create(:user, :supervisor))
      expect(summary.at_css(".keep-old")).to be_nil

      old_call
      sign_in_as(create(:user))
      expect(summary.at_css(".keep-old")).to be_nil
    end
  end
end
