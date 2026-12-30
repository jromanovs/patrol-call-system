require "rails_helper"

RSpec.describe "The summary of calls" do
  include_context "with records of the longest names"

  before { closed }

  it_behaves_like "a main screen" do
    let(:path) { calls_path(view: "summary") }
  end
end
