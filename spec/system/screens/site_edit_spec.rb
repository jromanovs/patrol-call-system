require "rails_helper"

RSpec.describe "The form of a site" do
  include_context "with records of the longest names"

  it_behaves_like "a main screen" do
    let(:path) { edit_guarded_site_path(site) }
  end
end
