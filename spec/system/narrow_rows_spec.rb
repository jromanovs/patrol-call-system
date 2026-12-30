require "rails_helper"

# #248: where a row is narrow, a number stays with its unit, a button keeps
# its label on one line, and the rows of a form keep their gap. The widths are
# walked in small steps, as a break falls where a line just ends.
RSpec.describe "Narrow rows" do
  include_context "without the seeded records"

  let(:site) do
    create(:guarded_site, name: "Demo Logistics Centre Kekava Rigas iela 22 north gate", number: "00000003",
                          address: create(:address, latitude: 56.9496, longitude: 24.1052))
  end
  let(:car) { create(:patrol_car, call_sign: "P-103") }

  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
    sign_in_as(create(:user, locale: "en"))
  end

  # The lines a piece of text takes: of an element, or of the words given within it.
  def lines(selector, words = nil)
    page.evaluate_script(<<~JS)
      (() => [ ...document.querySelectorAll(#{selector.to_json}) ].filter((element) => element.offsetParent).map((element) => {
        const range = document.createRange()
        const words = #{words.to_json}
        if (words) {
          const walker = document.createTreeWalker(element, NodeFilter.SHOW_TEXT)
          let node = walker.nextNode()
          while (node && !node.textContent.includes(words)) node = walker.nextNode()
          if (!node) return 0
          const start = node.textContent.indexOf(words)
          range.setStart(node, start)
          range.setEnd(node, start + words.length)
        } else range.selectNodeContents(element)
        const tops = []
        for (const rect of range.getClientRects()) if (rect.width > 1 && !tops.some((top) => Math.abs(top - rect.top) < 4)) tops.push(rect.top)
        return tops.length
      }))()
    JS
  end

  # Where each piece of the text of an element begins, in the order of the document.
  def word_tops(selector)
    page.evaluate_script(<<~JS)
      (() => { const walker = document.createTreeWalker(document.querySelector(#{selector.to_json}), NodeFilter.SHOW_TEXT)
               const range = document.createRange(); const tops = []
               for (let node = walker.nextNode(); node; node = walker.nextNode()) {
                 if (!node.textContent.trim()) continue
                 range.selectNodeContents(node)
                 tops.push(Math.round([ ...range.getClientRects() ].filter((rect) => rect.width > 1)[0].top))
               }
               return tops })()
    JS
  end

  def walked(widths, height = 900)
    widths.select do |width|
      emulate_screen(width, height)
      yield.any? { |count| count > 1 }
    end
  end

  it "keeps the minutes of a sent car with their number, at every width from 300 to 460 px" do
    CallStep.new(create(:alarm_call, guarded_site: site, received_at: 3.minutes.ago), create(:user)).dispatch(car)
    visit root_path
    expect(page).to have_css("[data-waiting-target=minutes]")

    expect(walked((300..460).step(2)) { lines("[data-waiting-target=minutes]") }).to eq([])
  end

  it "keeps the distance of an arrival far from the site with its unit, at every width from 768 to 1440 px", :aggregate_failures do
    call = create(:alarm_call, guarded_site: site)
    CallStep.new(call, create(:user)).dispatch(car)
    CallStep.new(call.reload, create(:user, :crew, patrol_car: car)).arrive(position: { latitude: "56.9518", longitude: "24.1052" })
    visit calls_path(call: call.id)
    expect(page).to have_css("tr.call-line", text: "from the site")
    distance = page.find("tr.call-line", text: "from the site").text[/\d+ m/]

    expect(walked((768..1440).step(8)) { lines("tr.call-line", distance) }).to eq([])
    # The words of the mark read in their order: none of them stands above the first.
    emulate_screen(1240, 900)
    tops = word_tops("tr.call-line .call-mark")
    expect(tops).to eq(tops.sort)
    # Beside a call that has arrived, Close panel keeps its one line too.
    expect(lines(".close-panel")).to eq([ 1 ])
  end

  it "keeps the label of Close panel on one line at 320, 393, 1240 and 1280 px" do
    call = create(:alarm_call, guarded_site: site)
    CallStep.new(call, create(:user)).dispatch(car)
    visit calls_path(call: call.id)
    expect(page).to have_css("#call-panel")

    expect(walked([ 320, 393, 1240, 1280 ]) { lines(".close-panel") }).to eq([])
  end

  it "keeps a gap between the alarm types and the zone in the form of the column, at 320 and 1280 px" do
    site
    visit root_path
    click_link "Register call"
    page.find("#calls-column [role=combobox]").send_keys(site.number)
    page.find(".site-options [role=option]", match: :first).click
    expect(page).to have_css("#calls-column .site-chosen")
    gaps = [ 320, 1280 ].map do |width|
      emulate_screen(width, 900)
      page.evaluate_script(<<~JS)
        (() => { const types = document.querySelector(".register-types"); const zone = types.parentElement.querySelector(".field")
                 return Math.round(zone.getBoundingClientRect().top - types.getBoundingClientRect().bottom) })()
      JS
    end

    expect(gaps).to all(be >= 8)
  end
end
