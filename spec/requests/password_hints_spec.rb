require "rails_helper"

# #144: a password has 12 characters or more and not more than 72 bytes; the
# sign-in page and the form of a user tell the limit as the profile does, so
# that a password of fewer than 72 letters with marks is not refused against
# its hint.
RSpec.describe "The hints of a password" do
  include_context "without the seeded records"

  %w[ en lv ru ].each do |locale|
    it "tell the limit as the profile does on the sign-in page and in the form of a user, in #{locale}", :aggregate_failures do
      profile = I18n.t("passwords.field.hints.password", locale:)

      get new_session_path, headers: { "HTTP_ACCEPT_LANGUAGE" => locale }
      expect(response.parsed_body.at_css("#password-hint").text).to eq(profile)

      sign_in_as(create(:user, :administrator, locale:))
      get new_user_path
      expect(response.parsed_body.at_css("#user_password_hint").text).to eq(profile)
    end
  end
end
