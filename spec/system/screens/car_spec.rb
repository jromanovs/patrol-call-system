require "rails_helper"

RSpec.describe "The page of a car" do
  include_context "with records of the longest names"

  before { sent && crew }

  it_behaves_like "a main screen" do
    let(:path) { patrol_car_path(car) }
  end
end
