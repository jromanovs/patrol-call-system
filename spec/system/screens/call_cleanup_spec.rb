require "rails_helper"

RSpec.describe "The deletion of old calls" do
  include_context "with records of the longest names"

  before { closed }

  it_behaves_like "a main screen" do
    let(:path) { new_call_cleanup_path }
  end
end
