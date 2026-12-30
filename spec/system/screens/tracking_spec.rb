require "rails_helper"

RSpec.describe "The tracking of cars" do
  include_context "with records of the longest names"

  before { car && nearest }

  it_behaves_like "a main screen" do
    let(:path) { tracking_path }
  end
end
