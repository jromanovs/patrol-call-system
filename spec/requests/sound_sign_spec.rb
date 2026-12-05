require "rails_helper"

# #200: the sign of a held sound stands on the pages of the staff, hidden
# until the browser says it holds the sound back; a crew has none.
RSpec.describe "The sign of a held sound on a page" do
  include_context "without the seeded records"

  def page = response.parsed_body

  it "waits on every page of the staff, in the header and as a line under it, and not on the crew's", :aggregate_failures do
    sign_in_as(create(:user))
    get calls_path
    expect(page.at_css(".site-header button.sound-off[hidden]").text.squish).to eq("Sound is off: press here")
    expect(page.at_css(".sound-line[hidden]").text.squish).to eq("Sound is off: tap the page")
    expect(page.at_css("[data-controller~=sound] [role=status]")).to be_present

    sign_in_as(create(:user, :crew, patrol_car: create(:patrol_car)))
    get crew_path
    expect(page.css(".sound-off, .sound-line")).to be_empty
  end
end
