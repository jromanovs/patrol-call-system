require "rails_helper"

# The column of calls beside the map, as a dispatcher sees and uses it
# (DSP-03): at the size of their screen, on a tablet and on a phone.
RSpec.describe "The column of calls on the main screen" do
  include_context "without the seeded records"

  let(:dispatcher) { create(:user, locale: "en") }

  def site(name)
    create(:guarded_site, name:, address: create(:address, full_address: "Jaņa Rozentāla laukums 1, Rīga, LV-1010"))
  end

  def waiting(name, **facts) = create(:alarm_call, guarded_site: site(name), **facts)

  def sent(name, **facts)
    waiting(name, **facts).tap { |call| CallStep.new(call, dispatcher).dispatch(create(:patrol_car)) }
  end

  def box(selector)
    page.evaluate_script("(({ top, bottom, left, right }) => ({ top, bottom, left, right }))" \
                         "(document.querySelector(#{selector.to_json}).getBoundingClientRect())")
  end

  # What is wider than its place, by its classes: what is cut or makes the
  # screen scroll sideways.
  def cut
    page.evaluate_script(<<~JS)
      [ document.documentElement, document.querySelector("main"), ...document.querySelectorAll("#calls-column, #calls-column *, .board-map .legend-button") ]
        .filter((part) => !part.closest(".visually-hidden") && (part.scrollWidth > part.clientWidth + 1 && part.clientWidth > 0
                  && getComputedStyle(part).display !== "inline" || part.getBoundingClientRect().right > innerWidth + 1))
        .map((part) => part.className || part.tagName)
    JS
  end

  # A refresh of the page as a change of a call makes it (DYN-01).
  def refresh_page
    page.execute_script(<<~JS)
      document.addEventListener("turbo:morph", () => { document.documentElement.dataset.refreshed = "yes" }, { once: true })
      Turbo.session.refresh(location.href)
    JS
    expect(page).to have_css("html[data-refreshed]")
  end

  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
    sign_in_as(dispatcher)
  end

  context "with one call that waits and three that have their car" do
    before do
      sent("Demo Warehouse 9", priority: :critical)
      sent("Demo Office 11", priority: :high)
      sent("Demo Shop 6", priority: :normal)
      waiting("Demo Office 5", priority: :low)
      visit root_path
    end

    it "shows all four without scrolling, the one that waits first, and the map beside them", :aggregate_failures do
      expect(page).to have_css(".call-card", count: 4)
      expect(page.all(".call-card .call-place").map(&:text)).to eq([ "Demo Office 5", "Demo Warehouse 9", "Demo Office 11", "Demo Shop 6" ])
      page.all(".call-card").each { |card| expect(card.rect.y + card.rect.height).to be <= page.evaluate_script("innerHeight") }
      expect(box("#calls-column")).to include("left" => 0, "right" => 480)
      expect(box(".board-map")["left"]).to eq(480)
      expect(cut).to be_empty
    end

    it "opens a row to its facts and actions, and closes it by a second press", :aggregate_failures do
      row = page.find(".call-row", text: "Demo Shop 6")
      expect(row).to have_no_button("Arrived")

      row.find(".call-row-button").click
      expect(row).to have_button("Arrived").and have_link("Edit").and have_css("[aria-expanded=true]")
      expect(page.find(".call-row", text: "Demo Office 11")).to have_no_button("Arrived")

      row.find(".call-row-button").click
      expect(row).to have_no_button("Arrived").and have_css("[aria-expanded=false]")
    end

    it "keeps an open row open, and the focus in it, over a refresh of the page (DYN-01)", :aggregate_failures do
      row = page.find(".call-row", text: "Demo Shop 6")
      row.find(".call-row-button").send_keys(:enter)
      page.execute_script("arguments[0].focus()", row.find_link("Edit"))
      refresh_page

      expect(page.find(".call-row", text: "Demo Shop 6")).to have_button("Arrived").and have_css("[aria-expanded=true]")
      expect(page.evaluate_script("document.activeElement.textContent.trim()")).to eq("Edit")
    end

    it "moves the call to those in progress once its car is sent, and says it has not accepted yet", :aggregate_failures do
      create(:patrol_car, call_sign: "P-03")
      page.find(".call-lead").click_link("Dispatch")
      page.find(".car-choice", text: "P-03").click

      expect(page).to have_css("h2", text: "Waiting for a car: 0").and have_css("h2", text: "In progress: 4").and have_no_css(".call-lead")
      expect(page.find(".call-row", text: "Demo Office 5")).to have_text("Low. P-03 sent, not accepted yet, 0 min")
    end

    it "opens the legend by its button on the map, closes it by the same, and remembers it", :aggregate_failures do
      expect(page).to have_no_css("#legend-panel")

      click_button "Legend"
      expect(page).to have_css("#legend-panel", text: "Waiting for a car").and have_css(".legend-button[aria-expanded=true]")
      visit root_path
      expect(page).to have_css("#legend-panel", text: "Waiting for a car")

      click_button "Legend"
      expect(page).to have_no_css("#legend-panel").and have_css(".legend-button[aria-expanded=false]")
      visit root_path
      expect(page).to have_css(".legend-button").and have_no_css("#legend-panel")
    end
  end

  # #166: the nearest free car is sent by one press of the button that names it.
  it "sends the nearest free car of the call that waits in one press", :aggregate_failures do
    waiting("Demo Office 5", priority: :low)
    create(:car_position, patrol_car: create(:patrol_car, call_sign: "P-03", position_source: :traccar))
    visit root_path

    expect(page.find(".call-lead")).to have_text("Nearest free car: P-03").and have_link("Other car")
    page.find(".call-lead").click_button("Dispatch P-03")

    expect(page).to have_text("P-03 dispatched to Demo Office 5").and have_css("h2", text: "Waiting for a car: 0")
    expect(page.find(".call-row", text: "Demo Office 5")).to have_text("Low. P-03 sent, not accepted yet, 0 min")
  end

  # #199: the mark of a long wait moves on in the browser as the minutes pass.
  it "marks a call that waits too long by words, and moves the mark on when the minute comes, without a reload",
     :aggregate_failures do
    waiting("Demo Office 5")
    visit root_path
    lead = page.find(".call-lead")
    expect(lead).to have_no_text("longer than")

    { 2 => "Waits longer than 1 min", 4 => "Overdue: waits longer than 3 min" }.each do |minutes, words|
      page.execute_script(<<~JS)
        Date.now = () => #{(minutes.minutes.from_now.to_f * 1000).to_i}
        Stimulus.getControllerForElementAndIdentifier(document.querySelector("#calls-column"), "waiting").recount()
      JS
      expect(lead).to have_text(words).and have_css(".waiting", text: "#{minutes} min")
      expect(lead.all(".wait-words > *").map(&:text)).to eq([ words ])
    end
  end

  context "with a call that waits and fifteen in progress" do
    before do
      15.times { |number| sent("Demo Office #{number + 10}", priority: :normal) }
      waiting("Demo Office 5", priority: :low)
      visit root_path
    end

    it "scrolls the rows and leaves the call that waits in view", :aggregate_failures do
      expect(page).to have_css(".call-row", count: 15)
      lead = box(".call-lead")
      page.execute_script("document.querySelector('.column-rows').scrollTop = 100000")

      expect(box(".call-lead")).to eq(lead)
      expect(box(".call-row:last-child")["bottom"]).to be <= page.evaluate_script("innerHeight")
      expect(page.evaluate_script("document.querySelector('.column-rows').scrollTop")).to be > 0
      expect(cut).to be_empty
    end

    it "lets the whole column scroll in a low window, so that every row is reached", :aggregate_failures do
      emulate_screen(1024, 420)
      visit root_path
      page.execute_script("document.querySelector('#calls-column').scrollTop = 100000")

      expect(page.evaluate_script("document.querySelector('#calls-column').scrollTop")).to be > 0
      expect(box(".call-row:last-child")["bottom"]).to be <= 421
    end
  end

  # Widths of a phone and of a tablet, in both themes (USR-09).
  [ [ 360, 740 ], [ 768, 1024 ] ].each do |width, height|
    %w[ light dark ].each do |theme|
      it "stands under the map, with nothing cut, at #{width} px in the #{theme} theme", :aggregate_failures do
        dispatcher.update!(theme:)
        sent("Demo Warehouse of the Northern District 9", priority: :critical)
        waiting("Demo Office 5", priority: :high)
        waiting("Demo Shop with a Very Long Name in Purvciems 12", priority: :normal)
        emulate_screen(width, height)
        visit root_path

        expect(page).to have_css("body[data-theme='#{theme}'] .call-card", count: 3)
        expect(box(".board-map")["bottom"]).to be <= box("#calls-column")["top"]
        expect(box("#calls-column")).to include("left" => 0, "right" => width)
        page.all(".call-row-button").each(&:click)
        expect(cut).to be_empty
        expect(page).to be_axe_clean.according_to(*%i[ wcag2a wcag2aa wcag21a wcag21aa ])
      end
    end
  end

  # For each row that waits: the width its text has, and whether the word of
  # its state stands on another line than the minutes after it.
  def waiting_rows
    page.evaluate_script(<<~JS)
      [ ...document.querySelectorAll(".call-row") ].map((row) => {
        const minutes = row.querySelector(".call-row-state [data-waiting-target='minutes']")
        const word = document.createRange()
        const text = minutes.previousSibling
        word.setStart(text, text.textContent.trimEnd().length - 1)
        word.setEnd(text, text.textContent.trimEnd().length)
        return { text: Math.round(row.querySelector("h3").getBoundingClientRect().width),
                 apart: Math.abs(word.getBoundingClientRect().top - minutes.getClientRects()[0].top) > 4 }
      })
    JS
  end

  # 320 and 390 px, in each language: a row's text keeps 14 rem beside its
  # button, or the button goes under it; no word of it is cut.
  [ 320, 390 ].product(%w[ en lv ru ]).each do |width, locale|
    it "keeps the minutes of a waiting row by their word at #{width} px in #{locale}", :aggregate_failures do
      dispatcher.update!(locale:)
      waiting("Demo Logistics Centre Kekava 12", priority: :critical)
      waiting("Demo Shop Brivibas 146", priority: :high, received_at: 2.minutes.ago)
      waiting("Demo Office Centre Skanste 7", priority: :normal, received_at: 12.minutes.ago)
      emulate_screen(width, 1100)
      visit root_path

      expect(page).to have_css(".call-row", count: 2)
      expect(waiting_rows).to all(include("apart" => false, "text" => be >= 224))
      expect(cut).to be_empty
    end
  end

  # Where the name of the system and the texts of the column start.
  def edges
    page.evaluate_script(<<~JS)
      (() => {
        const start = (part) => {
          const text = document.createRange()
          text.selectNodeContents(part)
          return Math.round(text.getBoundingClientRect().left)
        }
        return { brand: Math.round(document.querySelector(".brand").getBoundingClientRect().left),
                 texts: [ ...document.querySelectorAll(".column-head h2, .call-lead h3, .call-row .call-row-title, h2.column-part") ].map(start) }
      })()
    JS
  end

  # For each menu of the header: how far its right edge and that of its button
  # stand from the right edge of the window. Without anchor positioning, as in
  # a browser that lacks it, a menu stands at the right edge of the header's
  # content instead.
  def menus(anchored: true)
    page.execute_script(<<~JS) unless anchored
      for (const sheet of document.styleSheets) {
        for (let index = sheet.cssRules.length - 1; index >= 0; index -= 1) {
          if (sheet.cssRules[index].conditionText?.includes("anchor")) sheet.deleteRule(index)
        }
      }
    JS
    %w[ account theme language ].map do |menu|
      find("button[popovertarget='#{menu}-menu']").click
      edges = page.evaluate_script("[ '##{menu}-menu', '[popovertarget=#{menu}-menu]' ].map((part) => Math.round(innerWidth - document.querySelector(part).getBoundingClientRect().right))")
      page.driver.browser.action.send_keys(:escape).perform
      edges
    end
  end

  # The header of the main screen spans the window, at the edge of the other
  # pages; the column's text starts there too (#193).
  [ 1280, 1512, 1920 ].each do |width|
    it "starts the header and the column's text at one edge at #{width} px, with the menus by their buttons", :aggregate_failures do
      waiting("Demo Logistics Centre Kekava 12", priority: :critical)
      waiting("Demo Shop Brivibas 146", priority: :high)
      sent("Demo Office Centre Skanste 7", priority: :normal)
      emulate_screen(width, 900)
      visit root_path

      expect(edges).to eq("brand" => 24, "texts" => [ 24, 24, 24, 24, 24 ])
      expect(menus).to all(satisfy { |menu, button| menu == button })
      expect(menus(anchored: false).map(&:first)).to eq([ 24, 24, 24 ])
    end
  end

  it "keeps the header of another page centred in a wide window" do
    emulate_screen(1920, 900)
    visit calls_path

    expect(edges["brand"]).to eq(260)
  end

  it "reaches every row on a phone under the strip of a crew's SOS", :aggregate_failures do
    3.times { |number| sent("Demo Office #{number + 10}", priority: :normal) }
    create(:sos_call, raised_by: create(:patrol_car, call_sign: "P-12"))
    emulate_screen(393, 852)
    visit root_path
    page.execute_script("document.querySelector('#calls-column').scrollTop = 100000")
    last = page.all(".call-row-button").last

    expect(last.rect.y).to be_between(box("#calls-column")["top"], 852 - last.rect.height)
    last.click
    expect(page).to have_button("Arrived")
    expect(cut).to be_empty
  end

  it "keeps the name of the legend's button for a screen reader where only its sign is shown", :aggregate_failures do
    emulate_screen(393, 852)
    visit root_path

    expect(page.find_button("Legend").rect.width).to eq(44)
    click_button "Legend"
    expect(page).to have_css("#legend-panel", text: "Waiting for a car")
  end

  # BR-21: the strip stands over the screen, and the SOS is the first call.
  it "puts a crew's SOS first under its strip", :aggregate_failures do
    waiting("Demo Warehouse 9", priority: :critical)
    create(:sos_call, raised_by: create(:patrol_car, call_sign: "P-12"))
    visit root_path

    expect(page).to have_css("#sos-strips .sos-strip", text: "SOS from P-12")
    expect(page.find(".call-lead")).to have_text("Crew of P-12")
    expect(box("#sos-strips")["bottom"]).to be <= box("#calls-column")["top"]
    expect(cut).to be_empty
  end

  # #298: the report of a crew with the longest note it may write keeps its
  # row to three lines while the row is folded, so that the calls below stay
  # in view; the row opened shows the note whole.
  context "with a call the crew reported with the longest note" do
    let(:note) { "#{('The doors and windows are shut, no damage found, the owner was told by phone. ' * 13)[0, 999]}." }

    before do
      call = sent("Demo Warehouse 9", priority: :high).reload
      crew = create(:user, :crew, patrol_car: call.patrol_car)
      CallStep.new(call, crew).arrive
      CallStep.new(call.reload, crew).report("false_alarm", note)
      visit root_path
    end

    # The lines the report of the row shows, and whether some of it is hidden.
    def report_lines
      page.evaluate_script(<<~JS)
        (() => { const words = document.querySelector(".call-report > span")
                 const lines = Math.round(words.getBoundingClientRect().height / parseFloat(getComputedStyle(words).lineHeight))
                 return [ lines, words.scrollHeight > words.clientHeight + 1 ] })()
      JS
    end

    it "shows three lines of it at every width while the row is folded" do
      expect(page).to have_css(".call-report", text: note[0, 20])

      shown = [ [ 320, 640 ], [ 393, 852 ], [ 768, 1024 ], [ 1280, 800 ] ].to_h do |width, height|
        emulate_screen(width, height)
        [ width, report_lines ]
      end
      expect(shown).to eq(320 => [ 3, true ], 393 => [ 3, true ], 768 => [ 3, true ], 1280 => [ 3, true ])
    end

    it "shows the whole note once the row is opened", :aggregate_failures do
      emulate_screen(320, 640)
      page.find(".call-row-button", text: "Demo Warehouse 9").click

      expect(page).to have_css(".call-row-button[aria-expanded=true]")
      expect(report_lines.first).to be > 3
      expect(report_lines.last).to be(false)
    end
  end
end
