require "rails_helper"

RSpec.describe "The form of a call" do
  include_context "with records of the longest names"

  it_behaves_like "a main screen" do
    let(:path) { edit_call_path(sent) }
  end
end
