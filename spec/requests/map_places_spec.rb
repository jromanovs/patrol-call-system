require "rails_helper"

# #168: the sites the map of the board draws from zoom 15, the level of a
# block: a point and what a press on it tells, read once by the map.
RSpec.describe "The places of the sites on the map of the board" do
  include_context "without the seeded records"

  it "gives every site under an active contract as its id, its place, its contract number and its name",
     :aggregate_failures do
    site = create(:guarded_site, name: "Demo Office 1", address: create(:address, latitude: 56.9512, longitude: 24.104642))
    create(:guarded_site, :suspended)
    sign_in_as(create(:user))

    get places_map_path

    expect(response.media_type).to eq("application/json")
    expect(response.parsed_body).to eq([ [ site.id, 24.104642, 56.9512, site.contract_number, "Demo Office 1" ] ])
  end

  it "answers again only when a site has changed", :aggregate_failures do
    site = create(:guarded_site)
    sign_in_as(create(:user))
    get places_map_path
    seen = response.headers["ETag"]

    get places_map_path, headers: { "If-None-Match" => seen }
    expect(response).to have_http_status(:not_modified)

    travel(1.minute) { site.update!(name: "Demo Office 2") }
    get places_map_path, headers: { "If-None-Match" => seen }
    expect(response).to have_http_status(:ok)
  end

  it "keeps a crew on its own screen" do
    sign_in_as(create(:user, :crew))

    get places_map_path

    expect(response).to redirect_to(crew_path)
  end
end
