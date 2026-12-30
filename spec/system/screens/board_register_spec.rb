require "rails_helper"

RSpec.describe "The board with the form of a new call, a site chosen (#174, #244)" do
  include_context "with records of the longest names"

  before { waiting && nearest }

  it_behaves_like "a main screen" do
    let(:path) { root_path(register: 1) }
    let(:opened) do
      lambda do
        page.find("#calls-column [role=combobox]").send_keys(site.contract_number)
        page.find("[role=option]", text: site.number).click
        page.assert_selector(".site-chosen")
      end
    end
  end
end
