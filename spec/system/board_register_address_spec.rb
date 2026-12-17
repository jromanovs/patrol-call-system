require "rails_helper"

# #316: the form of a new call opened by its address (a bookmark, a reload,
# the way back) is in the column from the first paint, so that the board does
# not move under the dispatcher: the layout shift of that load stays within
# the 0.1 of a good page (web.dev, Web Vitals).
RSpec.describe "The call form opened by its address" do
  include_context "without the seeded records"

  let(:dispatcher) { create(:user, locale: "en") }

  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
    # A column with calls that wait and calls on their way, as in a shift.
    6.times { |index| create(:alarm_call, guarded_site: create(:guarded_site, name: "Demo Veikals #{index + 1}")) }
    2.times do |index|
      create(:alarm_call, guarded_site: create(:guarded_site, name: "Demo Noliktava #{index + 1}"))
        .tap { |call| CallStep.new(call, dispatcher).dispatch(create(:patrol_car, call_sign: "P-#{20 + index}")) }
    end
    sign_in_as(dispatcher)
  end

  # The layout shifts of the load as a browser counts them for the page:
  # those within half a second of an input are left out. Each names the
  # elements it moved, with their top and height before and after, so that a
  # failure on a slower machine tells what moved.
  def shifts
    page.evaluate_async_script(<<~JS)
      const done = arguments[0]
      const found = []
      const name = (node) => node ? [ node.tagName, node.id, node.className ].filter(String).join(" ") : "gone"
      const box = (rect) => [ Math.round(rect.y), Math.round(rect.height) ]
      new PerformanceObserver((list) => {
        for (const entry of list.getEntries()) {
          if (entry.hadRecentInput) continue
          const moved = entry.sources.map((source) => [ name(source.node), box(source.previousRect), box(source.currentRect) ])
          found.push({ value: entry.value, at: Math.round(entry.startTime), moved })
        }
      }).observe({ type: "layout-shift", buffered: true })
      setTimeout(() => done(found), 1000)
    JS
  end

  [ [ 320, 700 ], [ 393, 852 ], [ 768, 1024 ], [ 1280, 800 ], [ 1440, 900 ] ].each do |width, height|
    it "draws the form in the column from the first paint at #{width} px, without moving the board", :aggregate_failures do
      emulate_screen(width, height)
      visit root_path(register: 1)

      expect(page).to have_css("#calls-column #register-form [role=combobox]")
      moves = shifts
      expect(moves.sum { |move| move["value"] }).to be <= 0.1, "the board moved: #{moves.inspect}"
    end
  end

  # #320: a slow browser paints the page before it has read all of it, and
  # the map comes after the column in the page: its row above the column is
  # kept from the start, so that the column does not move when the map comes.
  # On GitHub the column moved down by the height of the map, 0.2688.
  it "keeps the place of the map above the column at 320 px before the map is read" do
    emulate_screen(320, 700)
    visit root_path(register: 1)
    expect(page).to have_css("#calls-column #register-form [role=combobox]")

    tops = page.evaluate_script(<<~JS)
      (() => {
        const top = () => Math.round(document.getElementById("calls-column").getBoundingClientRect().top)
        const before = top()
        document.querySelector(".board-map").remove()
        return [ before, top() ]
      })()
    JS
    expect(tops.uniq.size).to eq(1), "without the map the column moved from #{tops.first} to #{tops.last} px"
  end

  it "brings the calls back to the column when the form is cancelled", :aggregate_failures do
    visit root_path(register: 1)
    within("#calls-column") { click_link "Cancel" }

    expect(page).to have_current_path(root_path)
    expect(page).to have_css("#calls-column .column-lead", text: "Register call").and have_css("#calls-column .call-row", text: "Demo Noliktava 1")
  end
end
