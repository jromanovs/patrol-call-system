require "rails_helper"

# #177: on the crew's phone SOS and the one next step stand in a bar at the
# bottom of the window, the step first for the keyboard and a screen reader.
RSpec.describe "The bar of the crew screen" do
  include_context "without the seeded records"

  let(:car) { create(:patrol_car, call_sign: "P-12", position_source: :crew_phone) }
  let(:call) { create(:alarm_call, guarded_site: create(:guarded_site, name: "Demo Office 1")) }

  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
    sign_in_as(create(:user, :crew, patrol_car: car, locale: "en"))
  end

  def page = response.parsed_body

  def bar = page.at_css(".crew-bar")

  def step(*steps)
    CallStep.new(call, create(:user)).dispatch(car)
    steps.each { |name| CallStep.new(call.reload, create(:user)).public_send(name) }
    get crew_path
  end

  def role(part) = %w[ crew-position crew-call ].find { |name| part.classes.include?(name) } || (part["data-step"] ? "step" : "sos")

  it "orders the page as the position, the call, the step and SOS, the step before SOS", :aggregate_failures do
    step
    parts = page.css(".crew-position, .crew-call, .crew-bar [data-step], .crew-bar .button-sos")

    expect(parts.map { |part| role(part) }).to eq(%w[ crew-position crew-call step sos ])
    expect(bar.at_css("[data-step]")["data-step"]).to eq("accept")
  end

  it "names each step on its own sign in the bar", :aggregate_failures do
    step
    expect([ bar.at_css("[data-step]").text.squish, bar.css("[data-step] svg").size ]).to eq([ "Accept", 1 ])

    CallStep.new(call.reload, create(:user)).accept
    get crew_path
    expect([ bar.at_css("[data-step]")["data-step"], bar.at_css("[data-step]").text.squish ]).to eq(%w[ arrive Arrived ])

    CallStep.new(call.reload, create(:user)).arrive
    get crew_path
    # #178: the dispatcher closes unless the administrator says otherwise; the crew reports.
    expect(bar.at_css("[data-step]")["data-step"]).to eq("report")
  end

  it "keeps SOS in the bar without a call, and no step" do
    get crew_path

    expect([ bar.at_css(".button-sos").text.squish, bar.at_css("[data-step]") ]).to eq([ "SOS", nil ])
  end

  it "stands Navigate on the map, not in the bar", :aggregate_failures do
    step(:accept)

    expect(page.at_css(".crew-map a.route").text.squish).to eq("Navigate")
    expect(bar.at_css("a.route")).to be_nil
  end

  it "offers SOS in the dialog of the closing, so that it can be pressed while the dialog is open" do
    step(:accept, :arrive)
    get new_call_closing_path(call), headers: { "Turbo-Frame" => "modal" }

    expect(page.at_css("dialog a.button-sos[href='#{new_crew_sos_path}']").text.squish).to eq("SOS")
  end

  it "says the position in one line, with a button that asks for it, and what happens without a connection",
     :aggregate_failures do
    step

    expect(page.at_css(".crew-position-off button[data-action~='beacon#ask']").text.squish).to eq("Allow location")
    expect(page.at_css(".crew-offline[hidden]").text.squish).to eq("No connection: the steps are kept and sent when it returns")
  end
end
