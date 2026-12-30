require "rails_helper"

RSpec.describe "The settings" do
  include_context "with records of the longest names"

  it_behaves_like "a main screen" do
    let(:path) { settings_path }
  end
end
