require "rails_helper"

RSpec.describe "The map of the main screen (DSP-03, DSP-05, DYN-12)" do
  include_context "without the seeded records"

  let(:map) { "latvia-2026-10-02T142910Z.pmtiles" }
  let(:tried) { false }

  before do
    sign_in_as(create(:user))
    allow(MapBuild).to receive(:new).and_return(instance_double(MapBuild, current: map, attempted_since?: tried))
  end

  def page = response.parsed_body

  def markers = page.css("[data-map-target=site]")

  def site_at(name, **) = create(:guarded_site, name:, address: create(:address, **))

  # A call taken through the steps of the board up to the status asked for.
  def call_for(site, priority, status = :pending, **)
    call = create(:alarm_call, guarded_site: site, priority:, **)
    steps = CallStep.new(call, create(:user))
    steps.dispatch(create(:patrol_car)) if status.in?(%i[ dispatched on_scene ])
    steps.arrive if status == :on_scene
    steps.cancel("Test") if status == :cancelled
    call.reload
  end

  it "draws the current map file of Latvia, opened on Riga, with the credit of 1.6", :aggregate_failures do
    get root_path

    view = page.at_css("[data-controller=map]")
    expect(view["class"].split).to include("map-fill")
    expect(view["data-map-tiles-value"]).to eq("/tiles/#{map}")
    expect(view["data-map-pmtiles-value"]).to eq("/vendor/pmtiles-4.5.0/pmtiles.js")
    expect([ JSON.parse(view["data-map-center-value"]), view["data-map-zoom-value"] ]).to eq([ [ 24.1052, 56.9496 ], "11" ])
    expect(Nokogiri::HTML.fragment(view["data-map-attribution-value"]).text)
      .to eq("© OpenMapTiles © OpenStreetMap contributors")
    expect(page.at_css("link[rel=stylesheet][href='/vendor/maplibre-gl-6.11.2/maplibre-gl.css']")).to be_present
  end

  # Sites with calls in every state: the most urgent of two, a finished one,
  # one on site, one waiting, and a suspended contract.
  def sites_in_every_state
    office = site_at("Demo Office 1")
    call_for(office, :low)
    call_for(office, :critical, :dispatched)
    call_for(site_at("Demo Shop 2"), :high, :cancelled)
    call_for(site_at("Demo Office 3"), :normal, :on_scene)
    call_for(site_at("Demo Office 4"), :low)
    suspended = site_at("Suspended Site")
    call_for(suspended, :critical)
    suspended.suspended!
  end

  def contract(name) = GuardedSite.find_by!(name:).number

  # #168: at the scale of the city only a site with an active call is a mark
  # of the page; the others come from map_places and are drawn from zoom 15.
  it "marks every site with an active call by the state of its most urgent call and its contract number",
     :aggregate_failures do
    sites_in_every_state
    get root_path

    expect(markers.map { |site| site.to_h.values_at("data-label", "data-priority", "data-number", "data-sign") }).to eq([
      [ "Demo Office 1, critical call, car sent, not accepted", "critical", contract("Demo Office 1"), "going" ],
      [ "Demo Office 3, normal call, car on site", "normal", contract("Demo Office 3"), "there" ],
      [ "Demo Office 4, low call, waiting for a car", "low", contract("Demo Office 4"), "waiting" ]
    ])
    expect(page.at_css(".map-counts").text.squish).to eq("4 sites · 3 with an active call")
    expect(page.at_css("[data-controller=map]")["data-map-places-value"]).to eq(places_map_path)
  end

  it "tells beside a waiting site how long its call waits" do
    travel_to(2.minutes.ago) { call_for(site_at("Demo Office 1"), :high) }
    get root_path

    expect(markers.sole["data-wait"]).to eq("2 min")
  end

  # #168: thousands of sites leave the page of the board as small as a few.
  it "keeps the sites without a call out of the page, however many there are", :aggregate_failures do
    call_for(site_at("Demo Office 1"), :high)
    many_sites(10_000)
    get root_path

    expect(markers.size).to eq(1)
    expect(page.at_css(".map-counts").text.squish).to eq("10001 sites · 1 with an active call")
  end

  # Written by the database at once: through the factory they would take minutes.
  def many_sites(count)
    ActiveRecord::Base.connection.execute(<<~SQL)
      WITH added AS (
        INSERT INTO addresses (code, full_address, latitude, longitude, register_updated_on, created_at, updated_at)
        SELECT 800000000 + n, 'Demo iela ' || n || ', Rīga', 56.9 + n * 0.00001, 24.1, now(), now(), now() FROM generate_series(1, #{count}) n
        RETURNING id, code - 800000000 AS n
      )
      INSERT INTO guarded_sites (address_id, number, contract_number, name, client_name, keyholder_phone, site_type, district,
                                 contract_start_date, created_at, updated_at)
      SELECT id, lpad((50000 + n)::text, 8, '0'), 'C-' || (50000 + n), 'Demo Site ' || n, 'Demo Client', '+37100000001', 0, 0, now(), now(), now() FROM added
    SQL
  end

  it "marks a car whose crew marked Arrived far from the site, or without a position (CRW-09)" do
    create(:step_position, call: call_for(site_at("Demo Office 1"), :critical, :on_scene), distance: 1412)
    create(:step_position, call: call_for(site_at("Demo Office 3"), :normal, :on_scene),
                           latitude: nil, longitude: nil, accuracy: nil, distance: nil)
    travel_to(6.minutes.ago) { call_for(site_at("Demo Office 5"), :high, :dispatched) }
    get root_path

    expect(markers.map { |site| site.to_h.values_at("data-label", "data-sign") }).to eq([
      [ "Demo Office 1, critical call, arrived farther than 200 m from the site", "odd" ],
      [ "Demo Office 3, normal call, car on site, the phone gave no position", "there" ],
      [ "Demo Office 5, high call, not accepted for 5 min", "odd" ]
    ])
  end

  describe "the cars (TRK-03, BR-20)" do
    def cars
      page.css("[data-map-target=car]").map do |car|
        car.to_h.values_at("data-sign", "data-status", "data-latitude", "data-longitude", "data-label", "data-heading", "data-sos")
      end
    end

    let(:car) { create(:patrol_car, call_sign: "P-12", position_source: :traccar) }

    before do
      create(:car_position, patrol_car: car, latitude: 56.95, longitude: 24.1, recorded_at: 2.minutes.ago)
      create(:car_position, patrol_car: car, latitude: 56.9600, longitude: 24.1300, recorded_at: 61.seconds.ago)
      create(:patrol_car, call_sign: "P-21")
    end

    it "marks each tracked car with a position at its newest one, named with its status and age" do
      get root_path

      expect(cars).to eq([ [ "P-12", "available", "56.96", "24.13", "P-12, available, position 1 min ago", "59", nil ] ])
    end

    # #168: the car of a crew that asked for help is red on the map.
    it "marks the car of a crew with an active SOS" do
      create(:sos_call, raised_by: car)
      get root_path

      expect(cars.sole.last).to eq("true")
    end

    it "listens for the cars on the main screen only, apart from the calls" do
      get root_path

      expect(page.css("turbo-cable-stream-source").map { |source| Turbo::StreamsChannel.verified_stream_name(source["signed-stream-name"]) })
        .to contain_exactly("board", "cars", "sos:en")
    end

    it "names a position from a phone whose clock runs a little ahead as taken just now" do
      create(:car_position, patrol_car: car, recorded_at: 3.minutes.from_now)
      get root_path

      expect(cars.map { |car| car[4] }).to eq([ "P-12, available, position just now" ])
    end

    it "marks a car tracked by its crew's phone the same way" do
      car.update!(position_source: :crew_phone)
      get root_path

      expect(cars.map(&:first)).to eq([ "P-12" ])
    end

    it "marks no car that is not tracked" do
      car.update!(position_source: :not_tracked)
      get root_path

      expect(cars).to be_empty
    end
  end

  it "places each marker at the address of its site" do
    call_for(site_at("Demo Office 1", latitude: 56.9512, longitude: 24.104642), :high)

    get root_path

    expect(markers.first.to_h.values_at("data-latitude", "data-longitude")).to eq(%w[ 56.9512 24.104642 ])
  end

  it "shows the site and its active call in the details of a marker", :aggregate_failures do
    site = site_at("Demo Office 1", full_address: "Jēkaba iela 11, Rīga, LV-1050")
    call = travel_to(14.minutes.ago) { call_for(site, :critical, :dispatched, sensor_zone: 2) }

    get root_path

    details = markers.first.at_css(".map-popup")
    expect(details.at_css("a.map-popup-title")[:href]).to eq(guarded_site_path(site))
    expect(details.text.squish).to include("#{site.contract_number} · Jēkaba iela 11, Rīga, LV-1050",
                                           "Critical", "Dispatched", "14 min",
                                           "#{call.patrol_car.call_sign} sent at #{call.dispatched_at.strftime('%H:%M')} · not accepted · reminders stopped",
                                           "#{call.summary}, #{call.detail}")
    expect(details.at_css("a[href='#{call_path(call)}']").text).to eq("Open the call")
  end

  # #168: a site without a call whose details are open stays on the map at
  # every zoom.
  it "keeps a site without a call asked for on the map, and says it has no active call" do
    site = site_at("Demo Office 1")

    get root_path(site: site.id)

    expect(markers.first.at_css(".map-popup").text).to include("No active call")
  end

  it "explains the colours and the signs of the markers", :aggregate_failures do
    get root_path

    expect(page.css(".map-legend li").map { |item| item.text.squish })
      .to eq([ "C-00042 Waiting for a car", "C-00042 Car sent or on the way", "C-00042 Car on site",
               "C-00042 Not accepted for 5 min, or arrived farther than 200 m from the site",
               "No active call, shown from the level of a block",
               "P-12 Free car", "P-12 Car on a call", "P-12 Car of a crew that asked for help", "P-12 Car out of service",
               "Nearest free car of a waiting call", "SOS · P-12 Place of a crew's SOS",
               # #278: the legend tells the mark of a call taken from a partner.
               "00014177 Dashed frame: a call from a partner, at the place it gave, named by its number of the site or by the street" ])
    expect(page.css(".map-legend li .map-marker[data-sign]").map { |sign| [ sign["data-sign"], sign["data-origin"] ] })
      .to eq([ [ "waiting", nil ], [ "going", nil ], [ "there", nil ], [ "odd", nil ], [ "idle", nil ], %w[ waiting partner ] ])
  end

  # #168: the nearest free car of a waiting call is joined to its site.
  it "joins a waiting call to its nearest free car, with the distance in a straight line" do
    call_for(site_at("Demo Office 1", latitude: 56.9496, longitude: 24.1052), :high)
    near = ->(call_sign, longitude, status = :available) do
      create(:car_position, patrol_car: create(:patrol_car, call_sign:, status:, position_source: :traccar),
                            latitude: 56.9496, longitude:).patrol_car
    end
    near.call("P-07", 24.1852)
    free = near.call("P-03", 24.1482)
    near.call("P-12", 24.1052, :on_scene)
    get root_path

    expect(page.css("[data-map-target=way]").map { |way| way.to_h.values_at("data-from", "data-to", "data-car", "data-distance") })
      .to eq([ [ "[24.1482,56.9496]", "[24.1052,56.9496]", "map_patrol_car_#{free.id}", "2.6 km" ] ])
  end

  it "follows every change of a call on every open map (DYN-12)", :aggregate_failures do
    get root_path

    expect(page.at_css("turbo-cable-stream-source")["signed-stream-name"])
      .to eq(Turbo::StreamsChannel.signed_stream_name(:board))
    expect(page.at_css("meta[name=turbo-refresh-method]")[:content]).to eq("morph")
    expect(page.at_css("#map-canvas[data-map-target=canvas]").key?("data-turbo-permanent")).to be(true)
  end

  it "is never shown from Turbo's page cache, which would keep a copy of the old map" do
    get root_path

    expect(page.at_css("meta[name=turbo-cache-control]")[:content]).to eq("no-cache")
  end

  it "leaves the map libraries off the other pages, where only the small map controller loads", :aggregate_failures do
    get calls_path

    expect(page.css("link[rel=modulepreload]").pluck(:href).grep(/maplibre|map\/style/)).to eq([])
    expect(page.css("link[rel=stylesheet]").pluck(:href).grep(/maplibre/)).to eq([])
  end

  it "opens on a site when asked from its page", :aggregate_failures do
    site = site_at("Demo Office 1", latitude: 56.9512, longitude: 24.104642)

    get root_path(site: site.id)

    view = page.at_css("[data-controller=map]")
    expect([ JSON.parse(view["data-map-center-value"]), view["data-map-zoom-value"] ]).to eq([ [ 24.104642, 56.9512 ], "15" ])
    expect(view["data-map-open-value"]).to eq(markers.first[:id])
  end

  it "opens on Riga when the site asked for is not on the map" do
    site = create(:guarded_site, :suspended)

    get root_path(site: site.id)

    expect(JSON.parse(page.at_css("[data-controller=map]")["data-map-center-value"])).to eq([ 24.1052, 56.9496 ])
  end

  context "without a map file yet" do
    let(:map) { nil }

    it "keeps the board working, says the map is being prepared and starts the first build (STO-06)",
       :aggregate_failures do
      call_for(site_at("Demo Office 1"), :critical)

      expect { get root_path }.to have_enqueued_job(MapBuildJob)

      expect(page.at_css(".map-waiting").text).to include("Map is being prepared")
      expect(page.at_css("[data-controller=map]")).to be_nil
      expect(page.css(".call-card").size).to eq(1)
    end

    context "when a build was tried within the last hour" do
      let(:tried) { true }

      it "starts no other one, so visits never repeat a failed download", :aggregate_failures do
        expect { get root_path }.not_to have_enqueued_job(MapBuildJob)

        expect(MapBuild.new).to have_received(:attempted_since?).with(be_within(1.second).of(1.hour.ago))
        expect(page.at_css("main").text).to include("Map is being prepared")
      end
    end
  end

  it "leads the old map page address to the main screen, on the site asked for" do
    get map_path(site: 5)

    expect(response).to redirect_to(root_path(site: 5))
  end
end
