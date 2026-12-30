require "rails_helper"

RSpec.describe "The picture of the profile" do
  include_context "with records of the longest names"

  it_behaves_like "a main screen" do
    let(:path) { edit_profile_picture_path }
  end
end
