require "rails_helper"

RSpec.describe "The profile, another device signed out (#322)" do
  include_context "with records of the longest names"

  # The row of another device, with its Sign out, and the telling after a sign-out.
  before do
    user.sessions.create!(user_agent: "Mozilla/5.0 (Linux; Android 14) Chrome/131.0.0.0 Mobile Safari/537.36", ip_address: "46.109.33.7")
    user.sessions.create!(ip_address: "212.3.192.40")
  end

  it_behaves_like "a main screen" do
    let(:path) { profile_path }
    let(:opened) do
      lambda do
        click_on "Sign out of Chrome on Android"
        page.assert_selector(".flash", text: "Signed out of Chrome on Android")
        page.assert_selector(:button, "Sign out of Unknown browser on an unknown system")
      end
    end
  end
end
