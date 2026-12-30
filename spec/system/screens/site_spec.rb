require "rails_helper"

RSpec.describe "The page of a site" do
  include_context "with records of the longest names"

  before { waiting }

  it_behaves_like "a main screen" do
    let(:path) { guarded_site_path(site) }
  end
end
