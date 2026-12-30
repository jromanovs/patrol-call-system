require "rails_helper"

RSpec.describe "The form of a new site" do
  include_context "with records of the longest names"

  it_behaves_like "a main screen" do
    let(:path) { new_guarded_site_path }
  end
end
