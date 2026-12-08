require "rails_helper"

# #288: the head of the crew's call on the narrowest phone, in the language
# with the longest words.
RSpec.describe "The head of the crew's call" do
  include_context "without the seeded records"

  let(:car) { create(:patrol_car, call_sign: "P-12") }

  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
    CallStep.new(create(:alarm_call, priority: :critical), create(:user)).dispatch(car)
    sign_in_as(create(:user, :crew, patrol_car: car, locale: "ru"))
  end

  it "keeps the minutes since the call and their unit on one line at 320 px" do
    emulate_screen(320, 640)
    visit crew_path
    minutes = page.find(".crew-call-head .waiting .primary")

    lines = "(() => { const range = document.createRange(); range.selectNodeContents(arguments[0]); " \
            "return new Set([ ...range.getClientRects() ].map((rect) => Math.round(rect.top))).size })()"
    expect(page.evaluate_script(lines, minutes)).to eq(1)
  end
end
