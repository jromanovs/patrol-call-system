require "rails_helper"

RSpec.describe "The addresses" do
  include_context "with records of the longest names"

  before { site }

  it_behaves_like "a main screen" do
    let(:path) { addresses_path }
  end
end
