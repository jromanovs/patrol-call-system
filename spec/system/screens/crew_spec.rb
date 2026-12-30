require "rails_helper"

RSpec.describe "The crew screen" do
  include_context "with records of the longest names"

  before { sent }

  it_behaves_like "a main screen" do
    let(:path) { crew_path }
    let(:user) { crew.tap { |member| member.update!(locale: "en", theme: "light") } }
  end
end
