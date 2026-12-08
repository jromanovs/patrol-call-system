require "rails_helper"

# PRT-03, PRT-07: a tick of a rule or of a site stands beside its words.
RSpec.describe "The ticks of a partner" do
  include_context "without the seeded records"

  let(:partner) { create(:partner, cooperation: :site_list) }

  def beside?(selector)
    page.evaluate_script(<<~JS)
      [ ...document.querySelectorAll(#{selector.to_json}) ].every((label) => {
        const box = label.querySelector("input[type=checkbox]").getBoundingClientRect()
        const words = label.querySelector(".field-text").getBoundingClientRect()
        return words.left >= box.right && words.top < box.bottom
      })
    JS
  end

  before { sign_in_as(create(:user, :administrator, locale: "en")) }

  it "puts each tick of what we give beside its words" do
    visit edit_partner_path(partner, part: "give")

    expect(beside?(".ticks label.field-checkbox")).to be(true)
  end

  it "puts each tick of a site of the list beside its words" do
    create(:guarded_site)
    visit edit_partner_list_path(partner)

    expect(beside?(".choice-list label.field-checkbox")).to be(true)
  end
end
