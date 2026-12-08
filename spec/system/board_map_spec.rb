require "rails_helper"

# #168: the marks of the map of the board — a site with a call as a square
# with the sign of its state, a site without one from zoom 15, a car as an
# arrowhead, the way of the nearest free car, and a label at the edge for
# what is outside the view.
RSpec.describe "The marks of the map on the main screen" do
  include_context "without the seeded records"

  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
    sign_in_as(create(:user, locale: "en"))
  end

  # Whether the details of a mark and the button of the legend overlap.
  let(:meet) do
    <<~JS
      (() => {
        const one = document.querySelector(".maplibregl-popup").getBoundingClientRect()
        const other = document.querySelector(".legend-button").getBoundingClientRect()
        return one.left < other.right && other.left < one.right && one.top < other.bottom && other.top < one.bottom
      })()
    JS
  end

  def site(name, latitude, longitude) = create(:guarded_site, name:, address: create(:address, latitude:, longitude:))

  def call_at(place, status = :pending)
    call = create(:alarm_call, guarded_site: place, priority: :high)
    steps = CallStep.new(call, create(:user))
    steps.dispatch(create(:patrol_car)) if status.in?(%i[ dispatched on_scene ])
    steps.arrive if status == :on_scene
    call.reload
  end

  # Runs a script with the map controller as `map` once the map has drawn
  # what it was asked, and gives back what the script returns. #230: the map
  # is asked at every frame, not waited for by one event of idle, which
  # does not come again when the map is ready without a new frame.
  def on_map(script)
    page.evaluate_async_script(<<~JS)
      const done = arguments[0]
      const map = Stimulus.getControllerForElementAndIdentifier(document.querySelector("[data-controller~='map']"), "map").map
      const ask = () => { #{script} }
      const wait = () => (map.loaded() && !map.isMoving() ? done(ask()) : requestAnimationFrame(wait))
      setTimeout(wait, 0)
    JS
  rescue Selenium::WebDriver::Error::ScriptTimeoutError
    raise "the map did not become idle: #{map_state}"
  end

  # #230: what the map was doing when it did not become idle.
  def map_state
    page.evaluate_script(<<~JS)
      (() => {
        const map = Stimulus.getControllerForElementAndIdentifier(document.querySelector("[data-controller~='map']"), "map").map
        const canvas = map.getCanvas()
        const gl = canvas.getContext("webgl2") || canvas.getContext("webgl")
        const waiting = Object.keys(map.getStyle().sources).filter((id) => !map.isSourceLoaded(id))
        return JSON.stringify({ loaded: map.loaded(), style: map.isStyleLoaded(), tiles: map.areTilesLoaded(),
                                moving: map.isMoving(), lost: gl?.isContextLost(), waiting })
      })()
    JS
  end

  # A feature that crosses the edge of a tile is found once in each tile.
  def drawn(layer)
    on_map("return new Set(map.queryRenderedFeatures({ layers: [ '#{layer}' ] }).map(({ properties }) => JSON.stringify(properties))).size")
  end

  def zoom_to(zoom, (longitude, latitude)) = on_map("map.jumpTo({ zoom: #{zoom}, center: [ #{longitude}, #{latitude} ] }); return true")

  it "draws the sites without a call as grey squares from zoom 15, and none at the scale of the city", :aggregate_failures do
    call_at(site("Demo Office 1", 56.9496, 24.1052))
    3.times { |index| site("Demo Shop #{index}", 56.9500 + (index * 0.0005), 24.1060) }
    visit root_path

    expect(page).to have_css(".map-canvas .map-marker[data-sign=waiting]", count: 1)
    zoom_to(12, [ 24.1052, 56.9496 ])
    expect(drawn("idle-sites")).to eq(0)
    zoom_to(15, [ 24.1052, 56.9496 ])
    expect(drawn("idle-sites")).to eq(4)
  end

  # WCAG 2.5.8: the square of 12 px is pressed within 24 px.
  it "tells the name and the number of a site without a call pressed 10 px beside its square" do
    shop = site("Demo Shop 1", 56.9500, 24.1060)
    call_at(site("Demo Office 1", 56.9496, 24.1052))
    visit root_path
    expect(page).to have_css(".map-canvas .map-marker[data-sign=waiting]")
    zoom_to(16, [ 24.1060, 56.9500 ])
    x, y, width, height = on_map("const { x, y } = map.project([ 24.1060, 56.9500 ]); const box = map.getCanvas(); return [ x, y, box.clientWidth, box.clientHeight ]")
    page.driver.browser.action.move_to(find(".maplibregl-canvas").native, (x + 10 - (width / 2)).round, (y - (height / 2)).round).click.perform

    expect(page).to have_css(".maplibregl-popup", text: "Demo Shop 1")
    expect(page).to have_css(".maplibregl-popup", text: shop.number)
  end

  it "opens in the column the call of a square pressed on the map" do
    call_at(site("Demo Office 1", 56.9496, 24.1052), :dispatched)
    call_at(site("Demo Office 2", 56.9600, 24.1300), :on_scene)
    visit root_path

    find(".map-canvas .map-marker[data-sign=going]").click

    expect(page).to have_css(".call-row-button[aria-expanded=true]", text: "Demo Office 1")
  end

  # #278: a call taken from a partner, at the place the partner gave.
  def taken(number, latitude, longitude)
    call = Call.create!(type: "AlarmCall", origin: :partner, alarm_type: :intrusion, priority: :high, latitude:, longitude:,
                        site_copy: { "address_text" => "Tērbatas iela 71, Rīga, LV-1001", "number" => number })
    create(:handover, call:, partner: create(:partner, :ready, accepts_calls: true), direction: :received)
    call
  end

  def frame(mark, part = "borderTopStyle") = page.evaluate_script("getComputedStyle(arguments[0]).#{part}", mark)

  it "frames the mark of a call taken from a partner apart, and marks its call in the column when pressed", :aggregate_failures do
    taken("00014177", 56.9561, 24.1235)
    call_at(site("Demo Office 1", 56.9496, 24.1052), :dispatched)
    visit root_path

    mark = find(".map-canvas .map-marker[data-origin=partner]", text: "00014177")
    expect(frame(mark)).to eq("dashed")
    expect(frame(find(".map-canvas .map-marker[data-sign=going]"))).to eq("solid")
    mark.click
    expect(page).to have_css("[data-board-target=card].marked", text: "Tērbatas iela 71")
  end

  it "keeps the dashes of a partner's mark apart from its square in every state of its call" do
    steps = ->(call) { CallStep.new(call.reload, create(:user)) }
    taken("00014177", 56.9561, 24.1235)
    steps.(taken("00014178", 56.9520, 24.1330)).dispatch(create(:patrol_car))
    there = taken("00014179", 56.9440, 24.1180)
    steps.(there).dispatch(create(:patrol_car))
    steps.(there).arrive
    visit root_path

    marks = all(".map-canvas .map-marker[data-origin=partner]", count: 3)
    expect(marks.to_h { |mark| [ mark[:"data-sign"], frame(mark, "borderTopColor") == frame(mark, "backgroundColor") ] })
      .to eq("waiting" => false, "going" => false, "there" => false)
  end

  it "points from the edge of the map at a site of an active call outside the view, and goes to it when pressed",
     :aggregate_failures do
    near = site("Demo Office 1", 56.9496, 24.1052)
    far = call_at(site("Demo Office 2", 56.5110, 21.0136)).guarded_site
    visit root_path(site: near.id)

    expect(page).to have_css(".map-edge", text: far.number)
    find(".map-edge", text: far.number).click
    expect(page).to have_no_css(".map-edge", text: far.number)
  end

  it "turns a car along its last two positions, and joins the waiting call to the nearest free car", :aggregate_failures do
    call_at(site("Demo Office 1", 56.9496, 24.1052))
    car = create(:patrol_car, call_sign: "P-03", position_source: :traccar)
    create(:car_position, patrol_car: car, latitude: 56.9400, longitude: 24.0700, recorded_at: 2.minutes.ago)
    create(:car_position, patrol_car: car, latitude: 56.9410, longitude: 24.0730, recorded_at: 1.minute.ago)
    visit root_path

    expect(find(".map-canvas .car-marker", text: "P-03")).to have_css("svg[style*='rotate(59deg)']")
    expect(page).to have_css(".map-canvas .car-marker", text: /P-03\s+2\.\d km/)
    expect(drawn("ways")).to eq(1)
  end

  it "keeps the details of a square opened by the top right corner clear of the button of the legend" do
    emulate_screen(1280, 800)
    call_at(site("Demo Office 1", 56.9496, 24.1052), :dispatched)
    visit root_path
    expect(page).to have_css(".map-canvas .map-marker[data-sign=going]")
    on_map(<<~JS)
      const place = map.project([ 24.1052, 56.9496 ])
      map.panBy([ place.x - (map.getCanvas().clientWidth - 130), place.y - 150 ], { duration: 0 })
      return true
    JS
    find(".map-canvas .map-marker[data-sign=going]").click

    expect(page).to have_css(".maplibregl-popup")
    expect(page.evaluate_script(meet)).to be(false)
  end
end
