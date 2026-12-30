require "rails_helper"

RSpec.describe "The form of a new call" do
  include_context "with records of the longest names"

  before { site }

  it_behaves_like "a main screen" do
    let(:path) { new_call_path }
  end
end
