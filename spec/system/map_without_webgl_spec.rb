require "rails_helper"

# #331: a browser that gives the page no WebGL gets no map from MapLibre, as
# Chrome on a machine without a graphics card; the place of the map says why,
# and the rest of the page works.
RSpec.describe "The map in a browser without WebGL" do
  include_context "without the seeded records"

  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
  end

  # The browser is kept for the next examples, so what it was told is taken back.
  let(:told) { [] }

  after { told.each { |identifier| page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier:) } }

  # Every page the browser opens from now on draws no WebGL on a canvas.
  def without_webgl
    told << page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: <<~JS)["identifier"]
      const getContext = HTMLCanvasElement.prototype.getContext
      HTMLCanvasElement.prototype.getContext = function (kind, ...rest) {
        return kind.startsWith("webgl") || kind === "experimental-webgl" ? null : getContext.call(this, kind, ...rest)
      }
    JS
  end

  def site = create(:guarded_site, name: "Demo Office 5")

  it "says on the board why the map is not shown, and the waiting call is there" do
    create(:alarm_call, guarded_site: site)
    sign_in_as(create(:user, locale: "en"))
    without_webgl
    visit root_path

    expect(page).to have_css(".map-unavailable", text: "The map cannot be shown in this browser")
    expect(page).to have_css(".call-lead", text: "Demo Office 5")
  end

  it "keeps saying it after a refresh of the board, which keeps the map too (DYN-12)" do
    create(:alarm_call, guarded_site: site)
    sign_in_as(create(:user, locale: "en"))
    without_webgl
    visit root_path
    expect(page).to have_css(".map-unavailable", text: "The map cannot be shown in this browser")
    page.execute_script(<<~JS)
      document.addEventListener("turbo:morph", () => { document.documentElement.dataset.refreshed = "yes" }, { once: true })
      Turbo.session.refresh(location.href)
    JS

    expect(page).to have_css("html[data-refreshed]")
    expect(page).to have_css(".map-unavailable", text: "The map cannot be shown in this browser")
  end

  it "says it in the small map of the crew's phone" do
    car = create(:patrol_car, call_sign: "P-12")
    CallStep.new(create(:alarm_call, guarded_site: site), create(:user)).dispatch(car)
    emulate_screen(393, 852)
    sign_in_as(create(:user, :crew, patrol_car: car, locale: "en"))
    without_webgl
    visit crew_path

    expect(page).to have_css(".map-small .map-unavailable", text: "turn on graphics acceleration")
  end

  # What of the words is cut by their place, or stands under a button of the
  # page (the legend of the board, the way of the crew) at 320 px.
  def covered
    page.evaluate_script(<<~JS)
      (() => {
        const card = document.querySelector(".map-unavailable-card").getBoundingClientRect()
        const place = document.querySelector(".map-unavailable").getBoundingClientRect()
        const meets = (other) => card.left < other.right && other.left < card.right && card.top < other.bottom && other.top < card.bottom
        const cut = card.top < place.top - 1 || card.bottom > place.bottom + 1 || card.left < place.left - 1 || card.right > place.right + 1
        const under = [ ...document.querySelectorAll(".legend-button, .route") ].filter((button) => meets(button.getBoundingClientRect()))
        return [ cut && "cut by its place", ...under.map((button) => `under ${button.className}`) ].filter(Boolean)
      })()
    JS
  end

  it "keeps the words whole and clear of the legend on a board of 320 px" do
    create(:alarm_call, guarded_site: site)
    emulate_screen(320, 852)
    sign_in_as(create(:user, locale: "lv"))
    without_webgl
    visit root_path

    expect(page).to have_css(".map-unavailable:not([hidden])")
    expect(covered).to eq([])
  end

  it "keeps the words whole and clear of the way on the crew's phone of 320 px" do
    car = create(:patrol_car, call_sign: "P-12")
    CallStep.new(create(:alarm_call, guarded_site: site), create(:user)).dispatch(car)
    emulate_screen(320, 852)
    sign_in_as(create(:user, :crew, patrol_car: car, locale: "en"))
    without_webgl
    visit crew_path

    expect(page).to have_css(".map-unavailable:not([hidden])")
    expect(covered).to eq([])
  end

  it "shows the map and not the words in a browser that draws WebGL" do
    create(:alarm_call, guarded_site: site)
    sign_in_as(create(:user, locale: "en"))
    visit root_path

    expect(page).to have_css(".map-canvas .maplibregl-canvas")
    expect(page).to have_no_css(".map-unavailable", visible: :visible)
  end
end
