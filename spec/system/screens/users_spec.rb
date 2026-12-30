require "rails_helper"

RSpec.describe "The users" do
  include_context "with records of the longest names"

  before { crew }

  it_behaves_like "a main screen" do
    let(:path) { users_path }
  end
end
