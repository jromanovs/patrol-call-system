require "rails_helper"

# #200: while the browser holds the sound of an SOS back, every page of the
# staff says so, in the header or under it on a narrow window; the first
# click, tap or key press turns the sound on and the sign goes.
RSpec.describe "The sign of a held sound" do
  include_context "without the seeded records"

  # A browser that holds the sound back until a gesture, as a real one does
  # with a page that has not been touched.
  let(:held) do
    <<~JS
      window.AudioContext = class {
        constructor() { this.state = "suspended"; this.currentTime = 0; this.destination = {} }
        resume() { this.state = "running"; return Promise.resolve() }
        createOscillator() { return { frequency: {}, connect: (next) => next, start() {}, stop() {} } }
        createGain() { return { gain: {}, connect: (next) => next } }
      }
    JS
  end

  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
    page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: held)
  end

  it "stands in the header until the first key press, and stays away after a move by a link", :aggregate_failures do
    sign_in_as(create(:user, locale: "en"))
    visit calls_path

    expect(page).to have_css(".site-header .sound-off", text: "Sound is off: press here")
    expect(page).to have_no_css(".sound-line")
    page.find("body").send_keys("x")
    expect(page).to have_no_css(".sound-off").and have_css("[role=status]", text: "Sound is on", visible: :all)

    click_link "Sites"
    expect(page).to have_current_path(guarded_sites_path)
    expect(page).to have_no_css(".sound-off")
  end

  it "stands as a line under the header on a narrow window, until the first tap" do
    sign_in_as(create(:user, locale: "en"))
    emulate_screen(393, 852)
    visit calls_path

    expect(page).to have_css(".sound-line", text: "Sound is off: tap the page").and have_no_css(".site-header .sound-off")
    page.find("h1").click
    expect(page).to have_no_css(".sound-line")
  end
end
