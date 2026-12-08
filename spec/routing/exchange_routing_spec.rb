require "rails_helper"

# PRT-05, HND-16, EXP-04: the addresses of the exchange, each under its own name.
RSpec.describe "The routes of the exchange" do
  it "names the address of the messages and the address of one handover apart", :aggregate_failures do
    helpers = Rails.application.routes.url_helpers

    expect(helpers.exchange_messages_path).to eq("/exchange/v1/messages")
    expect(helpers.exchange_handover_path("HND-1")).to eq("/exchange/v1/handovers/HND-1")
    expect(post: "/exchange/v1/messages").to route_to("api/exchange#create")
    expect(get: "/exchange/v1/handovers/HND-1").to route_to("api/exchange#show", number: "HND-1")
  end
end
