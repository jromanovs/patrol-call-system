require "rails_helper"

RSpec.describe "The list of sites" do
  include_context "with records of the longest names"

  before { site }

  it_behaves_like "a main screen" do
    let(:path) { guarded_sites_path }
  end
end
