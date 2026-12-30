require "rails_helper"

RSpec.describe "The list of calls" do
  include_context "with records of the longest names"

  before { closed && waiting && sent }

  it_behaves_like "a main screen" do
    let(:path) { calls_path }
  end
end
