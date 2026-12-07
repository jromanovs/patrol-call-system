require "rails_helper"

# The browser of the system examples plays no sound on the speakers of the
# machine that runs them: the strips of an SOS sound every few seconds.
RSpec.describe "The browser of the system examples" do
  it "is started without sound" do
    visit "/up"

    expect(page.driver.options[:options].args).to include("--mute-audio")
  end
end
