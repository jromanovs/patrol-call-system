require "rails_helper"

# #200: the sign of a held sound stands on the pages of the staff; a crew has
# none. #316: a browser holds the sound back until a page loaded whole is
# touched, so the line comes shown with the page, and nothing under it moves
# when it would show; it is kept over the visits that follow, so that a sound
# turned on keeps it away.
RSpec.describe "The sign of a held sound on a page" do
  include_context "without the seeded records"

  def page = response.parsed_body

  it "waits on every page of the staff as a line under the header, and not on the crew's", :aggregate_failures do
    sign_in_as(create(:user))
    get calls_path
    line = page.at_css(".site-header button.sound-line#sound-line")
    expect([ line.text.squish, line.key?("hidden"), line.key?("data-turbo-permanent") ])
      .to eq([ "Sound is off: press here or anywhere on the page", false, true ])
    expect(page.at_css("[data-controller~=sound] [role=status]")).to be_present

    sign_in_as(create(:user, :crew, patrol_car: create(:patrol_car)))
    get crew_path
    expect(page.css(".sound-line")).to be_empty
  end
end
