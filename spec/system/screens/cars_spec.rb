require "rails_helper"

RSpec.describe "The list of cars" do
  include_context "with records of the longest names"

  before { sent && nearest }

  it_behaves_like "a main screen" do
    let(:path) { patrol_cars_path }
  end
end
