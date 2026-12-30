require "rails_helper"

# waiting_controller.js, #199: the mark of a long wait and the minutes of a
# call move on in the browser as the minutes pass.
RSpec.describe "The controller of the minutes of a wait" do
  include_context "without the seeded records"

  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
  end

  it "marks a call that waits too long by words, and moves the mark on when the minute comes, without a reload",
     :aggregate_failures do
    create(:alarm_call, guarded_site: create(:guarded_site, name: "Demo Office 5"))
    sign_in_as(create(:user, locale: "en"))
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
end
