require "rails_helper"

# #200: while the browser holds the sound of an SOS back, every page of the
# staff says so in a line under the header; the first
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

  it "stands under the header until the first key press, and stays away after a move by a link; " \
     "on a narrow window too, until the first tap", :aggregate_failures do
    sign_in_as(create(:user, locale: "en"))
    visit calls_path

    expect(page).to have_css(".site-header .sound-line", text: "Sound is off: press here or anywhere on the page")
    page.find("body").send_keys("x")
    expect(page).to have_no_css(".sound-line").and have_css("[role=status]", text: "Sound is on", visible: :all)

    click_link "Sites"
    expect(page).to have_current_path(guarded_sites_path)
    expect(page).to have_no_css(".sound-line")

    emulate_screen(393, 852)
    visit calls_path
    expect(page).to have_css(".sound-line", text: "Sound is off: press here or anywhere on the page")
    page.find("h1").click
    expect(page).to have_no_css(".sound-line")
  end

  # The line goes after the press, so that the press lands where it was aimed;
  # DYN-19: the hint under the strips of an SOS goes after the press as well.
  # #230: which controller handles a press first depends on which of them
  # loaded first. When the line of the header comes first, the sound may run
  # at once, and the strip meets in the same press a sound that runs. The
  # strip is connected again for the second press, so that its handlers come last.
  it "lets the first press reach what it was aimed at, and goes after it with the hint of the strip, " \
     "whichever of the two handles the press first", :aggregate_failures do
    create(:sos_call, raised_by: create(:patrol_car))
    sign_in_as(create(:user, locale: "en"))

    [ "", <<~JS ].each do |before|
      const strip = Stimulus.getControllerForElementAndIdentifier(document.querySelector("[data-controller~='sos']"), "sos")
      strip.disconnect()
      strip.connect()
    JS
      visit root_path
      expect(page).to have_css(".sos-hint").and have_css(".sound-line")
      page.execute_script(before)
      click_link "Register call"
      expect(page).to have_css("#register-form").and have_no_css(".sos-hint").and have_no_css(".sound-line")
    end
  end

  # #249: the press that takes the line away opens the menu of its button,
  # whichever button of the header it is.
  it "opens the menu of a button of the header with the first press, the line shown", :aggregate_failures do
    create(:sos_call, raised_by: create(:patrol_car))
    sign_in_as(create(:user, :supervisor, locale: "en"))

    %w[ language theme account ].each do |menu|
      visit calls_path(view: "summary", period: "7")
      expect(page).to have_css(".sound-line")
      find(".#{menu}-button").click
      expect(page).to have_css("##{menu}-menu:popover-open").and have_no_css(".sound-line")
    end
  end

  # #316: the line comes with the page, so that nothing under it moves when
  # it shows; DYN-19: the hint under the strips of an SOS as well.
  it "comes with the page, with the hint of a strip too, so that the page does not move under it", :aggregate_failures do
    sign_in_as(create(:user, locale: "en"))
    visit calls_path
    expect(page).to have_css(".sound-line")
    expect(layout_shifts.sum { |move| move["value"] }).to be <= 0.01

    create(:sos_call, raised_by: create(:patrol_car))
    visit calls_path
    expect(page).to have_css(".sound-line").and have_css(".sos-hint")
    expect(layout_shifts.sum { |move| move["value"] }).to be <= 0.01
  end
end
