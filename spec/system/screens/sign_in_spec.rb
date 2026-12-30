require "rails_helper"

# A visitor has no language and no theme of their own: the page follows the
# colour scheme of the browser (USR-09).
RSpec.describe "The sign-in page" do
  it "keeps the rules of accessibility in both colour schemes and does not scroll sideways on a phone", :aggregate_failures do
    visit new_session_path
    expect(page).to accessible

    prefer_colour_scheme("dark")
    expect(page.evaluate_script("matchMedia('(prefers-color-scheme: dark)').matches")).to be(true)
    expect(page).to accessible

    emulate_screen(320, 800)
    expect(page).to accessible
    [ nil, SystemHelpers::WIDE_FONT ].each do |font|
      dress_page(font:)
      expect(past_the_window).to eq(0)
    end
  end
end
