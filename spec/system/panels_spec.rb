require "rails_helper"

# #182: the panel of a site as a dispatcher uses it: the bar in view beside a
# long form, the keyboard from the list to the panel and back, the focus at a
# wrong field, and the panel as the screen of a phone.
RSpec.describe "The panel of a site" do
  include_context "without the seeded records"

  let(:dispatcher) { create(:user, locale: "en") }
  let!(:site) { create(:guarded_site, name: "Warehouse No. 3") }

  before { sign_in_as(dispatcher) }

  def bottom(selector) = page.evaluate_script("document.querySelector(#{selector.to_json}).getBoundingClientRect().bottom")

  it "keeps Save site in view beside the ten fields of the form at 1440 x 900", :aggregate_failures do
    visit edit_guarded_site_path(site)

    expect(page).to have_css("#thing-panel .panel-bar input[type=submit][value='Save site']")
    expect(bottom("#thing-panel .panel-bar")).to be <= page.evaluate_script("innerHeight")
    expect(page.evaluate_script("document.documentElement.scrollHeight")).to be <= page.evaluate_script("innerHeight")
  end

  it "puts the focus in a wrong contract number and keeps what was typed", :aggregate_failures do
    visit edit_guarded_site_path(site)
    fill_in "Contract number", with: "C-9002"
    click_on "Save site"

    expect(page).to have_css("#guarded_site_contract_number[aria-invalid=true]")
    expect(page.evaluate_script("document.activeElement.id")).to eq("guarded_site_contract_number")
    expect(find_field("Contract number").value).to eq("C-9002")
  end

  it "goes from the list to the panel and back by keyboard", :aggregate_failures do
    visit guarded_sites_path
    find("table a.thing-link").send_keys(:enter)

    expect(page).to have_css("#thing-panel h2", text: "Warehouse No. 3")
    expect(page.evaluate_script("document.activeElement.id")).to eq("thing-panel-title")
    find("#thing-panel a.close-panel").send_keys(:enter)

    expect(page).to have_no_css("#thing-panel section")
    expect(page.evaluate_script("document.activeElement.dataset.thing")).to eq(site.id.to_s)
  end

  it "takes the screen of a phone, with the bar at the bottom and nothing cut", :aggregate_failures do
    emulate_screen(360, 780)
    visit guarded_sites_path(site: site.id)

    expect(page).to have_css("#thing-panel h2", text: "Warehouse No. 3")
    expect(page).to have_no_css("table.data-table", visible: :visible)
    expect(bottom("#thing-panel .panel-bar")).to be_within(1).of(780)
    expect(page.evaluate_script("document.documentElement.scrollWidth")).to be <= 360
  end
end
