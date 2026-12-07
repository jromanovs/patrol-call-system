require "rails_helper"

# #217: the label of a site beside its square stays whole inside the map and
# clear of the attribution line, on the board and on the crew's phone. #243:
# so does the label of a car beside its arrowhead.
RSpec.describe "The label of a site at the edge of the map" do
  include_context "without the seeded records"

  let(:long) do
    Setting.current.update!(site_number_mask: "AAA-AAAA/9999-9999-A")
    create(:guarded_site, name: "Demo Port Terminal", number: "RIX-NORD/2026-0042-B",
                          address: create(:address, latitude: 56.9585, longitude: 24.1385))
  end

  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
  end

  # What of each label of a site or of a car goes past the map or over its
  # attribution, once the map has stopped moving and every label has taken its side.
  def faults
    expect(page).to have_no_css(".map-canvas .map-marker:not([data-side]), .map-canvas .car-marker:not([data-side])")
    page.document.synchronize(5) { measured.tap { |found| raise Capybara::ExpectationNotMet, found.join("; ") if found.any? } }
  rescue Capybara::ExpectationNotMet
    measured
  end

  def measured
    page.evaluate_script(<<~JS)
      (() => {
        const map = document.querySelector(".map-canvas").getBoundingClientRect()
        const credit = document.querySelector(".maplibregl-ctrl-attrib")?.getBoundingClientRect()
        const meets = (one, other) => one.left < other.right && other.left < one.right && one.top < other.bottom && other.top < one.bottom
        const labels = [ ...document.querySelectorAll(".map-canvas .map-marker .map-number, .map-canvas .car-marker .map-number") ]
        return labels.flatMap((label, index) => {
          const box = label.getBoundingClientRect()
          const out = box.left < map.left - 1 || box.right > map.right + 1 || box.top < map.top - 1 || box.bottom > map.bottom + 1
          // #243: nor over another label.
          const over = labels.slice(index + 1).filter((other) => meets(box, other.getBoundingClientRect())).map((other) => `${label.textContent} over ${other.textContent}`)
          return [ out && `${label.textContent} past the map`, credit && meets(box, credit) && `${label.textContent} over the attribution`, ...over ].filter(Boolean)
        })
      })()
    JS
  end

  it "keeps the label of a number of 20 signs whole on the crew's phone at 393 px" do
    car = create(:patrol_car, call_sign: "P-12")
    CallStep.new(create(:alarm_call, guarded_site: long), create(:user)).dispatch(car)
    emulate_screen(393, 852)
    sign_in_as(create(:user, :crew, patrol_car: car, locale: "en"))
    visit crew_path

    expect(page).to have_css(".map-canvas .map-marker", text: "RIX-NORD/2026-0042-B")
    expect(faults).to eq([])
  end

  it "keeps the labels of the sites at the edges of the board's map whole and clear of the attribution at 1280 px" do
    west = create(:guarded_site, name: "Demo Office", number: "00000021", address: create(:address, latitude: 56.9420, longitude: 24.0700))
    [ west, long ].each { |site| create(:alarm_call, guarded_site: site) }
    emulate_screen(1280, 800)
    sign_in_as(create(:user, locale: "en"))
    visit root_path

    expect(page).to have_css(".map-canvas .map-marker", text: "RIX-NORD/2026-0042-B")
    expect(faults).to eq([])
  end

  # #243: the board fits its map to its cars and the sites of its calls, so the
  # car farthest east stands at the right edge and the one farthest south at
  # the lower edge, by the attribution; at 320 px the label of the car east
  # meets that of the site.
  [ [ 1280, 800 ], [ 393, 852 ], [ 320, 640 ] ].each do |width, height|
    it "keeps the labels of the cars at the edges of the board's map whole and clear of the attribution at #{width} px" do
      create(:alarm_call, guarded_site: create(:guarded_site, address: create(:address, latitude: 56.9496, longitude: 24.1052)))
      create(:car_position, patrol_car: create(:patrol_car, call_sign: "P-12", position_source: :traccar), latitude: 56.9500, longitude: 24.1900)
      create(:car_position, patrol_car: create(:patrol_car, call_sign: "P-07", position_source: :traccar), latitude: 56.9100, longitude: 24.1500)
      emulate_screen(width, height)
      sign_in_as(create(:user, locale: "en"))
      visit root_path

      expect(page).to have_css(".map-canvas .car-marker", text: "P-12").and have_css(".map-canvas .car-marker", text: "P-07")
      expect(faults).to eq([])
    end
  end
end
