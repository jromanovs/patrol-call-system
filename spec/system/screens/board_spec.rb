require "rails_helper"

RSpec.describe "The board with its map (DSP-05), every row of a call opened" do
  include_context "with records of the longest names"

  before do
    waiting && sent && nearest
    create(:alarm_call, guarded_site: site, priority: :low)
  end

  it_behaves_like "a main screen" do
    let(:path) { root_path }
    let(:opened) { -> { page.all(".call-row-button", count: 2).each(&:click) } }
  end
end
