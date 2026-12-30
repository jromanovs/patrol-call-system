require "rails_helper"

# board_controller.js in the browser: the rows of the column, open and folded,
# and the legend of the map. What it does by itself with the cards of calls is
# in spec/javascript/board_controller_spec.rb.
RSpec.describe "The controller of the board" do
  include_context "without the seeded records"

  let(:dispatcher) { create(:user, locale: "en") }

  def waiting(name, **facts) = create(:alarm_call, guarded_site: create(:guarded_site, name:), **facts)

  def sent(name, **facts)
    waiting(name, **facts).tap { |call| CallStep.new(call, dispatcher).dispatch(create(:patrol_car)) }
  end

  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
    sign_in_as(dispatcher)
  end

  context "with one call that waits and two that have their car" do
    before do
      sent("Demo Office 11", priority: :high)
      sent("Demo Shop 6", priority: :normal)
      waiting("Demo Office 5", priority: :low)
    end

    def row(name) = page.find(".call-row", text: name)

    it "opens a row to its facts and actions, and closes it by a second press", :aggregate_failures do
      visit root_path
      expect(row("Demo Shop 6")).to have_no_button("Arrived")

      row("Demo Shop 6").find(".call-row-button").click
      expect(row("Demo Shop 6")).to have_button("Arrived").and have_link("Edit").and have_css("[aria-expanded=true]")
      expect(row("Demo Office 11")).to have_no_button("Arrived")
      row("Demo Shop 6").find(".call-row-button").click
      expect(row("Demo Shop 6")).to have_no_button("Arrived").and have_css("[aria-expanded=false]")
    end

    it "keeps an open row open, and the focus in it, over a refresh of the page (DYN-01), and moves the call to those in progress " \
       "once its car is sent, and says it has not accepted yet", :aggregate_failures do
      visit root_path
      row("Demo Shop 6").find(".call-row-button").send_keys(:enter)
      page.execute_script("arguments[0].focus()", row("Demo Shop 6").find_link("Edit"))
      refresh_page
      expect(row("Demo Shop 6")).to have_button("Arrived").and have_css("[aria-expanded=true]")
      expect(page.evaluate_script("document.activeElement.textContent.trim()")).to eq("Edit")

      create(:patrol_car, call_sign: "P-03")
      page.find(".call-lead").click_link("Dispatch")
      page.find(".car-choice", text: "P-03").click
      expect(page).to have_css("h2", text: "Waiting for a car: 0").and have_css("h2", text: "In progress: 3").and have_no_css(".call-lead")
      expect(row("Demo Office 5")).to have_text("Low. P-03 sent, not accepted yet, 0 min")
    end
  end

  it "opens the legend by its button on the map, closes it by the same, and remembers it", :aggregate_failures do
    visit root_path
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
