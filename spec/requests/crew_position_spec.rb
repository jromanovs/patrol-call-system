require "rails_helper"

RSpec.describe "The crew's phone as the position source (TRK-04, BR-20)" do
  include_context "without the seeded records"

  let(:car) { create(:patrol_car, call_sign: "P-07", position_source: :crew_phone) }
  let(:crew) { create(:user, :crew, patrol_car: car) }
  let(:place) { { latitude: 56.95, longitude: 24.1, accuracy: 9.4 } }

  def page = response.parsed_body

  before { CrewPositionsController::COUNTS.clear }

  describe "sent by the crew screen" do
    before { sign_in_as(crew) }

    it "is kept for the crew's car with its source and the time it came, and moves the car on the main screens",
       :aggregate_failures do
      allow(Turbo::StreamsChannel).to receive(:broadcast_refresh_later_to)
      travel_to(Time.zone.local(2026, 10, 3, 12, 4)) { post crew_position_path, params: place, as: :json }

      expect(response).to have_http_status(:no_content)
      expect(car.car_positions.sole).to have_attributes(source: "crew_phone", latitude: 56.95, longitude: 24.1, accuracy: 9,
                                                        recorded_at: Time.zone.local(2026, 10, 3, 12, 4))
      expect(Turbo::StreamsChannel).to have_received(:broadcast_refresh_later_to).with(:cars)
    end

    it "deletes no older position when a new one comes: that is the nightly job's (TRK-05)" do
      old = create(:car_position, patrol_car: car, source: :crew_phone, recorded_at: 25.months.ago,
                                  created_at: 25.months.ago)
      post crew_position_path, params: place, as: :json

      expect(CarPosition.exists?(old.id)).to be(true)
    end

    it "is kept from every phone of the car's crew that has the screen open", :aggregate_failures do
      post crew_position_path, params: place, as: :json
      sign_in_as(create(:user, :crew, patrol_car: car))
      post crew_position_path, params: place.merge(latitude: 56.96), as: :json

      expect(car.car_positions.order(:id).map { |position| position.latitude.to_f }).to eq([ 56.95, 56.96 ])
      expect(CarPosition.latest.sole.latitude.to_f).to eq(56.96)
    end

    it "is not kept when the car's source is another one, and the screen is told to stop", :aggregate_failures do
      car.update!(position_source: :traccar)
      post crew_position_path, params: place, as: :json

      expect(response).to have_http_status(:conflict)
      expect(CarPosition.count).to eq(0)
    end

    it "is refused off the earth", :aggregate_failures do
      post crew_position_path, params: place.merge(latitude: 91), as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(CarPosition.count).to eq(0)
    end

    it "is answered 429 beyond 10 a minute from one user" do
      statuses = Array.new(11) { post(crew_position_path, params: place, as: :json) && response.status }

      expect(statuses.tally).to eq(204 => 10, 429 => 1)
    end
  end

  it "is the crew's only, and nobody's without a sign-in", :aggregate_failures do
    post crew_position_path, params: place, as: :json
    expect(response).to redirect_to(new_session_path)

    sign_in_as(create(:user))
    post crew_position_path, params: place, as: :json
    expect(response).to have_http_status(:forbidden)

    expect(CarPosition.count).to eq(0)
  end

  describe "with the forms protected, as in production" do
    around do |example|
      ActionController::Base.allow_forgery_protection = true
      example.run
    ensure
      ActionController::Base.allow_forgery_protection = false
    end

    it "is refused without the page's token", :aggregate_failures do
      sign_in_as(crew)
      post crew_position_path, params: place, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(CarPosition.count).to eq(0)
    end
  end

  describe "on the crew screen" do
    before { sign_in_as(crew) }

    it "gives the script the words it reads out, sending or not" do
      get crew_path

      expect(page.at_css("#crew-position").to_h.values_at("data-beacon-sending-text-value", "data-beacon-silent-text-value"))
        .to eq([ "This phone sends the car's position", "The phone gives no position" ])
    end

    it "says that this phone sends the car's position, every 30 seconds while the screen is open", :aggregate_failures do
      get crew_path

      block = page.at_css("#crew-position")
      expect(block.to_h.values_at("data-controller", "data-beacon-url-value", "data-beacon-interval-value", "data-action"))
        .to eq([ "beacon", crew_position_path, "30000",
                 "turbo:morph@document->beacon#restore visibilitychange@document->beacon#send" ])
      expect(block.key?("data-turbo-permanent")).to be(false)
      expect(block.at_css("p.visually-hidden[role=status][data-beacon-target=status]").text).to eq("")
      expect(block.css("[data-beacon-target=on][role], [data-beacon-target=off][role]")).to be_empty
      expect(JSON.parse(page.at_css("script[type=importmap]").text)["imports"]).to have_key("controllers/beacon_controller")
      expect(block.at_css("[data-beacon-target=on]").text.squish)
        .to start_with("This phone sends the car's position Every 30 seconds while this screen is open. Last sent")
      # #177: the warning has a button that asks for the position again.
      expect(block.at_css("[data-beacon-target=off]").text.squish)
        .to eq("The phone gives no position Allow location for this app in the phone's settings. Allow location")
      expect(block.css("[data-beacon-target=on][hidden], [data-beacon-target=off][hidden]").size).to eq(2)
    end

    it "says nothing of positions for a car with another source" do
      car.update!(position_source: :traccar)
      get crew_path

      expect(page.at_css("#crew-position")).to be_nil
    end
  end
end
