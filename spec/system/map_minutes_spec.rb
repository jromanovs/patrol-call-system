require "rails_helper"

# #208: the minutes beside the square of a site whose call waits for a car
# follow the column of the board once a minute, without a reload.
RSpec.describe "The minutes of a waiting call on the map" do
  include_context "without the seeded records"

  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
    sign_in_as(create(:user, locale: "en"))
  end

  it "shows the same minutes as the column after a minute without a reload", :aggregate_failures do
    create(:alarm_call, guarded_site: create(:guarded_site, number: "00000021"), received_at: 3.minutes.ago - 5.seconds)
    visit root_path

    expect(page).to have_css(".map-canvas .map-marker", text: "00000021 3 min")
    page.execute_script(<<~JS)
      const later = Date.now() + 2 * 60_000
      Date.now = () => later
      for (const [ element, name ] of [ [ "#calls-column", "waiting" ], [ "[data-controller~='map']", "map" ] ]) {
        Stimulus.getControllerForElementAndIdentifier(document.querySelector(element), name).recount()
      }
    JS

    expect(page).to have_css(".call-lead .waiting .primary", text: "5 min")
    expect(page).to have_css(".map-canvas .map-marker", text: "00000021 5 min")
    expect(find(".map-canvas .map-marker", text: "00000021")["aria-label"]).to start_with("00000021 5 min,")
  end
end
