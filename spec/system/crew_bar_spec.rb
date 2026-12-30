require "rails_helper"

# #177: the crew's phone keeps SOS and the next step in a bar at the bottom of
# the window, whatever the call holds; a step is not lost without a
# connection, and a second press right after a step does not take the next.
RSpec.describe "The bar of the crew screen" do
  include_context "without the seeded records"

  let(:car) { create(:patrol_car, call_sign: "P-12", position_source: :crew_phone) }
  let(:site) do
    create(:guarded_site, name: "Demo Logistics Centre Kekava Rigas iela 22 north gate warehouse block B",
                          access_notes: "Gate code 4471. The keyholder waits at the north entrance after 22:00. " * 4,
                          address: create(:address, full_address: "Rīgas iela 22, Ķekava, LV-2123"))
  end
  let(:call) { create(:alarm_call, guarded_site: site, priority: :critical) }

  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
    CallStep.new(call, create(:user)).dispatch(car)
    sign_in_as(create(:user, :crew, patrol_car: car, locale: "en"))
  end

  def bottom(selector) = page.evaluate_script("document.querySelector(#{selector.to_json}).getBoundingClientRect().bottom")

  def left(selector) = page.evaluate_script("document.querySelector(#{selector.to_json}).getBoundingClientRect().left")

  def network(offline)
    page.driver.browser.execute_cdp("Network.emulateNetworkConditions", offline:, latency: 0, downloadThroughput: -1, uploadThroughput: -1)
  end

  # Where the bar and its parts stand on each phone, the page not scrolled.
  def bars
    visit crew_path
    [ [ 320, 640 ], [ 360, 640 ], [ 390, 844 ], [ 393, 852 ] ].map do |width, height|
      emulate_screen(width, height)
      expect(bottom(".crew-bar")).to be_within(1).of(height)
      expect(bottom(".crew-bar .button-sos")).to be <= height
      expect(page.evaluate_script("scrollY")).to eq(0)
      yield height if block_given?
      left(".crew-bar .button-sos")
    end
  end

  # #249: SOS stands at the left in every state, as the bar is meant, also
  # after the report, when no step stands beside it.
  it "keeps the next step and SOS in the window without scrolling on every phone, and SOS at the left whether a step stands beside it or not",
     :aggregate_failures do
    beside = bars { |height| expect(bottom(".crew-bar [data-step='accept']")).to be <= height }
    CallStep.new(call.reload, create(:user)).arrive
    CallStep.new(call.reload, create(:user, :crew, patrol_car: car)).report("false_alarm", "")

    expect(bars).to eq(beside)
    expect(page).to have_no_css(".crew-bar [data-step]")
  end

  def outside?(step, width)
    emulate_screen(width, 640)
    page.evaluate_script("arguments[0].getBoundingClientRect().right > window.innerWidth || arguments[0].scrollWidth > arguments[0].clientWidth", step)
  end

  # #288: the longest steps, in every language, whole inside their buttons
  # on the narrowest phones (CRW-01, WCAG 1.4.10).
  it "shows the whole name of each step on narrow phones in every language, and lets SOS be pressed while the dialog of the closing is open",
     :aggregate_failures do
    CallStep.new(call.reload, create(:user)).arrive
    cut = %w[ lv ru en ].product(%w[ dispatcher crew ]).flat_map do |locale, closer|
      User.find_by!(patrol_car: car).update!(locale:)
      Setting.current.update!(closer:)
      visit crew_path
      step = page.find(".crew-bar [data-step]")
      [ 320, 360 ].filter_map { |width| [ locale, step["data-step"], width ] if outside?(step, width) }
    end

    expect(cut).to eq([])

    # #178: the crew closes, as before the setting of who closes.
    page.find(".crew-bar [data-step='close']").click
    page.find("dialog[open]").click_link("SOS")
    expect(page).to have_css("dialog[open]", text: "Send SOS?")
  end

  it "takes one step for two presses in a row on the main button" do
    visit crew_path
    page.find(".crew-bar [data-step='accept']").click
    page.find(".crew-bar [data-step='arrive']").click

    expect(page).to have_css(".crew-bar [data-step='arrive']")
    expect(call.reload.status).to eq("accepted")
  end

  it "keeps a step pressed without a connection and sends it when the connection returns", :aggregate_failures do
    visit crew_path
    network(true)
    expect(page).to have_text("No connection: the steps are kept and sent when it returns")
    page.find(".crew-bar [data-step='accept']").click
    expect(page).to have_text("Accept will be sent when the connection returns")
    expect(call.reload.status).to eq("dispatched")

    network(false)
    expect(page).to have_css(".crew-bar [data-step='arrive']")
    expect(call.reload.status).to eq("accepted")
  end
end
