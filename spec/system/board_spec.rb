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

  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
    sign_in_as(dispatcher)
  end

  # #166: the nearest free car is sent by one press of the button that names it.
  it "shows all four calls without scrolling, the one that waits first, and the map beside them, " \
     "and sends the nearest free car of the call that waits in one press", :aggregate_failures do
    sent("Demo Warehouse 9", priority: :critical)
    sent("Demo Office 11", priority: :high)
    sent("Demo Shop 6", priority: :normal)
    waiting("Demo Office 5", priority: :low)
    create(:car_position, patrol_car: create(:patrol_car, call_sign: "P-03", position_source: :traccar))
    visit root_path
    expect(page.all(".call-card .call-place", count: 4).map(&:text)).to eq([ "Demo Office 5", "Demo Warehouse 9", "Demo Office 11", "Demo Shop 6" ])
    expect(page.all(".call-card").map { |card| card.rect.y + card.rect.height }).to all(be <= page.evaluate_script("innerHeight"))
    expect([ box("#calls-column").values_at("left", "right"), box(".board-map")["left"], cut ]).to eq([ [ 0, 480 ], 480, [] ])

    expect(page.find(".call-lead")).to have_text("Nearest free car: P-03").and have_link("Other car")
    page.find(".call-lead").click_button("Dispatch P-03")
    expect(page).to have_text("P-03 dispatched to Demo Office 5").and have_css("h2", text: "Waiting for a car: 0")
    expect(page.find(".call-row", text: "Demo Office 5")).to have_text("Low. P-03 sent, not accepted yet, 0 min")
  end

  # #298: the report of a crew with the longest note it may write keeps its
  # row to three lines while the row is folded, so that the calls below stay
  # in view; the row opened shows the note whole.
  def reported(name)
    call = sent(name, priority: :high).reload
    crew = create(:user, :crew, patrol_car: call.patrol_car)
    CallStep.new(call, crew).arrive
    CallStep.new(call.reload, crew).report("false_alarm", "#{('The doors and windows are shut, no damage found, the owner was told by phone. ' * 13)[0, 999]}.")
  end

  # The window is so low that eight rows are more than it holds.
  it "scrolls the rows and leaves the call that waits in view, lets the whole column scroll in a low window, and shows the longest note " \
     "of a crew in three lines while its row is folded", :aggregate_failures do
    reported("Demo Warehouse 9")
    7.times { |number| sent("Demo Office #{number + 10}", priority: :normal) }
    waiting("Demo Office 5", priority: :low)
    emulate_screen(1440, 700)
    visit root_path
    expect(page).to have_css(".call-row", count: 8)
    expect { expect(scrolled(".column-rows")).to be > 0 }.not_to(change { box(".call-lead") })
    expect(box(".call-row:last-child")["bottom"]).to be <= 700
    expect(cut).to be_empty

    emulate_screen(1024, 420)
    expect(scrolled("#calls-column")).to be > 0
    expect(box(".call-row:last-child")["bottom"]).to be <= 421
    expect_note_folded_and_opened
  end

  def expect_note_folded_and_opened
    shown = [ 1280, 768, 393, 320 ].index_with { |width| emulate_screen(width, 800) && report_lines }
    expect(shown).to eq(1280 => [ 3, true ], 768 => [ 3, true ], 393 => [ 3, true ], 320 => [ 3, true ])

    page.find(".call-row-button", text: "Demo Warehouse 9").click
    expect(page).to have_css(".call-row-button[aria-expanded=true]")
    expect(report_lines).to match([ be > 3, false ])
  end

  # The lines the report of the row shows, and whether some of it is hidden.
  def report_lines
    page.evaluate_script(<<~JS)
      (() => { const words = document.querySelector(".call-report > span")
               const lines = Math.round(words.getBoundingClientRect().height / parseFloat(getComputedStyle(words).lineHeight))
               return [ lines, words.scrollHeight > words.clientHeight + 1 ] })()
    JS
  end

  # Scrolls a part to its end; how far it went.
  def scrolled(selector)
    page.evaluate_script("((part) => { part.scrollTop = 100000; return part.scrollTop })(document.querySelector(#{selector.to_json}))")
  end

  # For each row that waits: the width its text has, and whether the word of
  # its state stands on another line than the minutes after it.
  def waiting_rows
    page.evaluate_script(<<~JS)
      [ ...document.querySelectorAll(".calls-waiting .call-row") ].map((row) => {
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
  def expect_rows_whole(locale)
    expect(page).to have_css("html[lang=#{locale}] .call-row", count: 3)
    [ 320, 390 ].each do |width|
      emulate_screen(width, 1100)
      expect(waiting_rows).to match([ { "apart" => false, "text" => be >= 224 } ] * 2), "#{locale}, #{width} px"
      expect(cut).to be_empty, "#{locale}, #{width} px"
    end
  end

  # Widths of a phone and of a tablet (USR-09).
  def expect_under_the_map(width, height)
    emulate_screen(width, height)
    expect(box(".board-map")["bottom"]).to be <= box("#calls-column")["top"]
    expect([ *box("#calls-column").values_at("left", "right"), cut ]).to eq([ 0, width, [] ])
  end

  it "keeps the minutes of a waiting row by their word at 320 and 390 px in every language, and stands under the map " \
     "with nothing cut at 360 and 768 px, every row opened", :aggregate_failures do
    sent("Demo Warehouse of the Northern District 9", priority: :critical)
    waiting("Demo Shop with a Very Long Name in Purvciems 12", priority: :critical)
    waiting("Demo Shop Brivibas 146", priority: :high, received_at: 2.minutes.ago)
    waiting("Demo Office Centre Skanste 7", priority: :normal, received_at: 12.minutes.ago)

    %w[ en lv ru ].each do |locale|
      dispatcher.update!(locale:)
      visit root_path
      expect_rows_whole(locale)
    end
    page.all(".call-row-button").each(&:click)
    expect_under_the_map(360, 740)
    expect_under_the_map(768, 1024)
  end

  # BR-21: the strip stands over the screen, and the SOS is the first call.
  it "puts a crew's SOS first under its strip, and reaches every row under it on a phone, " \
     "where the legend's button keeps its name for a screen reader", :aggregate_failures do
    3.times { |number| sent("Demo Office #{number + 10}", priority: :normal) }
    create(:sos_call, raised_by: create(:patrol_car, call_sign: "P-12"))
    visit root_path
    expect(page).to have_css("#sos-strips .sos-strip", text: "SOS from P-12").and have_css(".call-lead", text: "Crew of P-12")
    expect(box("#sos-strips")["bottom"]).to be <= box("#calls-column")["top"]
    expect(cut).to be_empty

    emulate_screen(393, 852)
    expect(page.find_button("Legend").rect.width).to eq(44)
    scrolled("#calls-column")
    last = page.all(".call-row-button").last
    expect(last.rect.y).to be_between(box("#calls-column")["top"], 852 - last.rect.height)
    last.click
    expect(page).to have_button("Arrived")
    expect(cut).to be_empty
  end
end
