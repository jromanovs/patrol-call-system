require "rails_helper"

# #179: the screen Calls as a dispatcher uses it: the filter while typing,
# the panel of a call beside the list by keyboard and by mouse, and the rows
# as cards on a phone.
RSpec.describe "The screen of calls" do
  include_context "without the seeded records"

  let(:dispatcher) { create(:user, locale: "en") }
  let(:warehouse) { create(:guarded_site, name: "Warehouse No. 3") }
  let(:shop) { create(:guarded_site, name: "Demo Shop Brivibas 146") }

  before do
    create(:alarm_call, guarded_site: shop, received_at: 2.hours.ago, priority: :low)
    create(:alarm_call, guarded_site: warehouse, received_at: 1.hour.ago, priority: :critical)
    sign_in_as(dispatcher)
    visit calls_path
  end

  def sites = all("table.calls-table tr.call-line td.site").map(&:text)

  it "follows the search while it is typed and keeps the text, the focus and the filter in the address",
     :aggregate_failures do
    field = find("input[name=q]")
    field.send_keys("wareh")

    expect(page).to have_css("tr.call-line", count: 1)
    expect(sites).to eq([ "#{warehouse.number} Warehouse No. 3" ])
    expect(page.evaluate_script("document.activeElement.name")).to eq("q")
    expect(field.value).to eq("wareh")
    expect(Rack::Utils.parse_query(URI(current_url).query)).to eq("q" => "wareh", "period" => "30")
  end

  it "applies a choice of Filters at once, shows it as a tag and keeps it after a reload", :aggregate_failures do
    click_on "Filters"
    within("#filter-sheet") { check "Low", allow_label_click: true }

    expect(page).to have_css(".chosen a.tag", text: "Priority: Low")
    expect(page).to have_css("#filter-sheet:popover-open")
    expect(sites).to eq([ "#{shop.number} Demo Shop Brivibas 146" ])

    visit current_url
    expect(sites).to eq([ "#{shop.number} Demo Shop Brivibas 146" ])
    click_on "Summary"
    expect(page).to have_css("#figure-calls .figure-value", text: "1")
  end

  it "opens a call in the panel beside the list by keyboard, and goes back to its row", :aggregate_failures do
    link = first("tr.call-line a.call-link")
    link.send_keys(:enter)

    expect(page).to have_css("#call-panel h2", text: "Warehouse No. 3")
    expect(page.evaluate_script("document.activeElement.id")).to eq("call-panel-title")
    expect(page).to have_css("table.calls-table", visible: :visible)
    expect(page.evaluate_script("document.querySelector('#call-panel').getBoundingClientRect().left"))
      .to be > page.evaluate_script("document.querySelector('table.calls-table').getBoundingClientRect().right") - 1

    find("#call-panel a.close-panel").send_keys(:enter)
    expect(page).to have_no_css("#call-panel section")
    expect(page.evaluate_script("document.activeElement.dataset.call")).to eq(Call.find_by(guarded_site: warehouse).id.to_s)
  end

  it "opens a call by a press anywhere on its row, and marks the row", :aggregate_failures do
    find("tr.call-line", text: "Demo Shop").find("td.priority").click

    expect(page).to have_css("#call-panel h2", text: "Demo Shop Brivibas 146")
    expect(page).to have_css("tr.call-line[aria-current=true]", text: "Demo Shop")
    expect(URI(current_url).query).to eq("call=#{Call.find_by(guarded_site: shop).id}")
  end

  it "shows a row as a card of three lines on a phone, and nothing scrolls sideways", :aggregate_failures do
    emulate_screen(360, 780)
    visit calls_path

    lines = page.evaluate_script(<<~JS)
      [ ...document.querySelector("tr.call-line").querySelectorAll("td") ].filter((cell) => cell.offsetHeight > 0)
        .map((cell) => Math.round(cell.getBoundingClientRect().top)).filter((top, index, all) => all.indexOf(top) === index).length
    JS
    expect(lines).to eq(3)
    expect(page.evaluate_script("document.documentElement.scrollWidth")).to be <= 360
  end

  # #269: the panel takes the window of a phone, and its rows are not stretched to fill it.
  it "keeps the parts of the panel of a call together on a phone, and its buttons at their height",
     :aggregate_failures do
    emulate_screen(393, 852)
    visit calls_path
    first("tr.call-line a.call-link").click
    expect(page).to have_css("#call-panel h2")

    expect(spare_lines(".call-panel-place", ".call-panel-what")).to eq([ 0, 0 ])
    expect(find("#call-panel").find_link("Dispatch").evaluate_script("this.offsetHeight")).to be <= 44
  end

  # How many lines higher each part is than the lines its text takes: the
  # number of lines depends on the fonts of the machine, a stretched part does not.
  def spare_lines(*selectors)
    page.evaluate_script(<<~JS)
      #{selectors.to_json}.map((selector) => document.querySelector(selector)).map((part) => {
        const height = parseFloat(getComputedStyle(part).lineHeight)
        const texts = document.createTreeWalker(part, NodeFilter.SHOW_TEXT)
        const tops = []
        while (texts.nextNode()) {
          const range = document.createRange()
          range.selectNodeContents(texts.currentNode)
          tops.push(...[ ...range.getClientRects() ].filter((box) => box.width > 0).map((box) => box.top))
        }
        const lines = tops.toSorted((a, b) => a - b).filter((top, index, all) => index === 0 || top - all[index - 1] > height / 2)
        return Math.round((part.offsetHeight / height - lines.length) * 100) / 100
      })
    JS
  end
end
