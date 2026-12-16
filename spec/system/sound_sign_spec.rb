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

  it "stands under the header until the first key press, and stays away after a move by a link", :aggregate_failures do
    sign_in_as(create(:user, locale: "en"))
    visit calls_path

    expect(page).to have_css(".site-header .sound-line", text: "Sound is off: press here or anywhere on the page")
    page.find("body").send_keys("x")
    expect(page).to have_no_css(".sound-line").and have_css("[role=status]", text: "Sound is on", visible: :all)

    click_link "Sites"
    expect(page).to have_current_path(guarded_sites_path)
    expect(page).to have_no_css(".sound-line")
  end

  # The line goes after the press, so that the press lands where it was aimed.
  it "lets the first press reach what it was aimed at, and goes after it" do
    sign_in_as(create(:user, locale: "en"))
    visit root_path
    expect(page).to have_css(".sound-line")
    click_link "Register call"

    expect(page).to have_css("#register-form").and have_no_css(".sound-line")
  end

  # DYN-19: the hint under the strips of an SOS goes after the press as well.
  it "lets the first press reach its aim while an SOS waits, with the hint of the strip" do
    create(:sos_call, raised_by: create(:patrol_car))
    sign_in_as(create(:user, locale: "en"))
    visit root_path
    expect(page).to have_css(".sos-hint").and have_css(".sound-line")
    click_link "Register call"

    expect(page).to have_css("#register-form").and have_no_css(".sos-hint")
  end

  # #230: which controller handles a press first depends on which of them
  # loaded first. When the line of the header comes first, the sound may run
  # at once, and the strip meets in the same press a sound that runs. The
  # strip is connected again here, so that its handlers come last.
  it "lets the hint of the strip go after a press that finds the sound running" do
    create(:sos_call, raised_by: create(:patrol_car))
    sign_in_as(create(:user, locale: "en"))
    visit root_path
    expect(page).to have_css(".sos-hint").and have_css(".sound-line")
    page.execute_script(<<~JS)
      const strip = Stimulus.getControllerForElementAndIdentifier(document.querySelector("[data-controller~='sos']"), "sos")
      strip.disconnect()
      strip.connect()
    JS
    click_link "Register call"

    expect(page).to have_css("#register-form").and have_no_css(".sos-hint").and have_no_css(".sound-line")
  end

  # #249: the press that takes the line away opens the menu of its button,
  # whichever button of the header it is.
  %w[ language theme account ].each do |menu|
    it "opens the #{menu} menu with the first press, the line shown" do
      create(:sos_call, raised_by: create(:patrol_car))
      sign_in_as(create(:user, :supervisor, locale: "en"))
      visit calls_path(view: "summary", period: "7")
      expect(page).to have_css(".sound-line")
      find(".#{menu}-button").click

      expect(page).to have_css("##{menu}-menu:popover-open").and have_no_css(".sound-line")
    end
  end

  # #316: the line comes with the page, so that nothing under it moves when
  # it shows; the layout shifts are counted as a browser counts them.
  def shift
    page.evaluate_async_script(<<~JS)
      const done = arguments[0]
      let sum = 0
      new PerformanceObserver((list) => {
        for (const entry of list.getEntries()) if (!entry.hadRecentInput) sum += entry.value
      }).observe({ type: "layout-shift", buffered: true })
      setTimeout(() => done(sum), 1000)
    JS
  end

  it "comes with the page, so that the page does not move under it" do
    sign_in_as(create(:user, locale: "en"))
    visit calls_path
    expect(page).to have_css(".sound-line")

    expect(shift).to be <= 0.01
  end

  # DYN-19: the hint under the strips of an SOS as well.
  it "comes with the page while an SOS waits, with the hint of the strip, so that the page does not move" do
    create(:sos_call, raised_by: create(:patrol_car))
    sign_in_as(create(:user, locale: "en"))
    visit calls_path
    expect(page).to have_css(".sound-line").and have_css(".sos-hint")

    expect(shift).to be <= 0.01
  end

  it "stands under the header on a narrow window too, until the first tap" do
    sign_in_as(create(:user, locale: "en"))
    emulate_screen(393, 852)
    visit calls_path

    expect(page).to have_css(".sound-line", text: "Sound is off: press here or anywhere on the page")
    page.find("h1").click
    expect(page).to have_no_css(".sound-line")
  end
end
