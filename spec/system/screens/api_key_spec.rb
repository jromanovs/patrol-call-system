require "rails_helper"

RSpec.describe "The API key" do
  include_context "with records of the longest names"

  it_behaves_like "a main screen" do
    let(:path) { api_key_path }
  end
end
