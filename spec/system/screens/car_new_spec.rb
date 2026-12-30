require "rails_helper"

RSpec.describe "The form of a new car" do
  include_context "with records of the longest names"

  it_behaves_like "a main screen" do
    let(:path) { new_patrol_car_path }
  end
end
