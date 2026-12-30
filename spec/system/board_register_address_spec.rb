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

  # #320: a slow browser paints the page before it has read all of it, and
  # the map comes after the column in the page: its row above the column is
  # kept from the start, so that the column does not move when the map comes.
  # On GitHub the column moved down by the height of the map, 0.2688.
  def tops_with_and_without_the_map
    page.evaluate_script(<<~JS)
      (() => {
        const top = () => Math.round(document.getElementById("calls-column").getBoundingClientRect().top)
        const before = top()
        document.querySelector(".board-map").remove()
        return [ before, top() ]
      })()
    JS
  end

  it "draws the form in the column from the first paint at every width, without moving the board, " \
     "and keeps the place of the map above it before the map is read", :aggregate_failures do
    [ [ 320, 700 ], [ 393, 852 ], [ 768, 1024 ], [ 1280, 800 ], [ 1440, 900 ] ].each do |width, height|
      emulate_screen(width, height)
      visit root_path(register: 1)

      expect(page).to have_css("#calls-column #register-form [role=combobox]")
      moves = layout_shifts
      expect(moves.sum { |move| move["value"] }).to be <= 0.1, "at #{width} px the board moved: #{moves.inspect}"
      expect(tops_with_and_without_the_map.uniq.size).to eq(1), "without the map the column moved" if width == 320
    end
  end

  it "brings the calls back to the column when the form is cancelled", :aggregate_failures do
    visit root_path(register: 1)
    within("#calls-column") { click_link "Cancel" }

    expect(page).to have_current_path(root_path)
    expect(page).to have_css("#calls-column .column-lead", text: "Register call").and have_css("#calls-column .call-row", text: "Demo Noliktava 1")
  end
end
