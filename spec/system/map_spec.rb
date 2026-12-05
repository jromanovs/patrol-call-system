require "rails_helper"

# DSP-05: the first view of the map on the main screen holds its cars and the
# sites of its active calls, and none of them stands under a button (#192).
RSpec.describe "The first view of the map on the main screen" do
  include_context "without the seeded records"

  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
    sign_in_as(create(:user, locale: "en"))
  end

  def riga = MapsHelper::RIGA

  # A place so many pixels right of and below Riga in its view at zoom 11,
  # where a pixel takes 360 / (512 * 2 ** 11) degrees of longitude.
  def near_riga(right, below)
    degree = 360.0 / (512 * (2**11))
    [ riga.first + (right * degree), riga.last - (below * degree * Math.cos(riga.last * Math::PI / 180)) ]
  end

  def car(call_sign, (longitude, latitude))
    create(:car_position, patrol_car: create(:patrol_car, call_sign:, position_source: :traccar), longitude:, latitude:)
  end

  def call(name, (longitude, latitude), **facts)
    create(:alarm_call, guarded_site: create(:guarded_site, name:, address: create(:address, longitude:, latitude:)), **facts)
  end

  # The zoom and the centre of the map.
  def camera
    page.evaluate_script(<<~JS).map { |number| number.round(4) }
      (({ map }) => [ map.getZoom(), ...map.getCenter().toArray() ])(
        Stimulus.getControllerForElementAndIdentifier(document.querySelector("[data-controller~='map']"), "map"))
    JS
  end

  # The marks outside the map, and those a button or the credit covers.
  def hidden_marks
    page.evaluate_script(<<~JS)
      (() => {
        const map = document.querySelector(".map-canvas").getBoundingClientRect()
        const over = [ ...document.querySelectorAll(".board-map .maplibregl-ctrl, .board-map .legend-button") ]
          .map((part) => part.getBoundingClientRect()).filter((part) => part.width > 0)
        const meet = (one, other) => one.left < other.right && other.left < one.right && one.top < other.bottom && other.top < one.bottom
        return [ ...document.querySelectorAll(".map-canvas .car-marker, .map-canvas .map-marker") ]
          .filter((mark) => mark.textContent.trim())
          .map((mark) => [ mark.textContent.trim(), mark.getBoundingClientRect() ])
          .filter(([ , box ]) => box.left < map.left || box.right > map.right || box.top < map.top || box.bottom > map.bottom
                                 || over.some((part) => meet(box, part)))
          .map(([ name ]) => name)
      })()
    JS
  end

  [ [ 320, 700 ], [ 390, 772 ], [ 768, 1024 ] ].each do |width, height|
    it "holds every car and every site with a call clear of the buttons at #{width} px", :aggregate_failures do
      # The corner of the zoom buttons in the view on Riga at zoom 11.
      map_height = (height * 0.32).clamp(128, 416)
      car("P-03", near_riga((width / 2) - 35, (map_height / 2) - 40))
      car("P-07", near_riga(-60, -30))
      call("Demo Logistics Centre Kekava 12", near_riga(-120, -50), priority: :critical)
      call("Demo Shop Brivibas 146", near_riga(40, 20), priority: :high)
      call("Demo Office Centre Skanste 7", near_riga(90, -60), priority: :normal)
      emulate_screen(width, height)
      visit root_path

      expect(page).to have_css(".map-canvas .car-marker", count: 2)
      expect(page).to have_css(".map-canvas .map-marker", text: /\AC-\d{5}/, count: 3)
      expect(hidden_marks).to be_empty
      expect(camera.first).to be > 9
    end
  end

  it "opens on Riga at zoom 11 without cars and calls" do
    create(:guarded_site, name: "Demo Pharmacy Gertrudes 33")
    visit root_path

    expect(page).to have_css(".map-canvas .maplibregl-canvas")
    expect(camera).to eq([ 11, *riga ].map { |number| number.round(4) })
  end

  it "comes no nearer than zoom 15 to a single car" do
    car("P-03", near_riga(10, 10))
    visit root_path

    expect(page).to have_css(".map-canvas .car-marker")
    expect(camera.first).to eq(15)
  end

  it "opens on the site asked for at zoom 15, whatever the cars" do
    car("P-03", near_riga(-150, 80))
    site = call("Demo Shop Brivibas 146", near_riga(40, 20), priority: :high).guarded_site
    visit root_path(site: site.id)

    expect(page).to have_css(".map-canvas .map-marker", text: site.contract_number)
    expect(camera).to eq([ 15, *site.address.then { |address| [ address.longitude, address.latitude ] } ].map { |number| number.to_f.round(4) })
  end
end
