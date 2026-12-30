require "rails_helper"

RSpec.describe "The form of a new user" do
  include_context "with records of the longest names"

  before { car }

  it_behaves_like "a main screen" do
    let(:path) { new_user_path }
  end
end
