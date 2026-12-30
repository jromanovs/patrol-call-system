# What every main screen keeps (4.3, USR-09), seen on one page opened in the
# fullest state the example gives it, with the longest names: the rules of
# axe-core at 1440 and at 320 px, the colours of both themes, and no
# scrolling sideways at 320 px in any language, in a wide font too.
#
# A file of spec/system/screens gives the address of its screen (path), and
# makes the records the screen shows.
RSpec.shared_context "with records of the longest names" do
  include_context "without the seeded records"

  let(:car) { create(:patrol_car, call_sign: "P-12") }
  let(:site) do
    create(:guarded_site, name: "Demo Shop with a Very Long Name in Purvciems 12", client_name: "Demo Trading House of the Northern District SIA",
                          address: create(:address, full_address: "Krišjāņa Valdemāra iela 145/147, Rīga, LV-1013"))
  end
  let(:sent) { step(create(:alarm_call, guarded_site: site, priority: :normal)) { |steps| steps.dispatch(car) } }
  # #166: the call that waits is offered this car.
  def nearest = create(:car_position, patrol_car: create(:patrol_car, call_sign: "P-03", position_source: :traccar))

  let(:crew) do
    create(:user, :crew, patrol_car: car, name: "Demo Crew of the Northern District", email_address: "demo.crew.of.the.northern.district@example.com")
  end
  let(:user) do
    create(:user, :administrator, name: "Demo Dispatcher", locale: "en", theme: "light", email_address: "demo.dispatcher.of.the.city@example.com")
  end

  def waiting = create(:alarm_call, guarded_site: site, priority: :critical, alarm_type: :panic, sensor_zone: 2)

  def closed
    step(create(:alarm_call, guarded_site: site, priority: :critical, received_at: 2.hours.ago)) do |steps|
      steps.dispatch(car)
      steps.arrive
      steps.close("false_alarm", nil)
    end
  end

  def step(call)
    yield CallStep.new(call, create(:user))
    call
  end

  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
  end
end

RSpec.shared_examples "a main screen" do
  # What the example does on the page before it is looked at.
  let(:opened) { -> { } }

  # In the letters of the page and in wide ones.
  def overflow
    [ nil, SystemHelpers::WIDE_FONT ].map do |font|
      dress_page(font:)
      past_the_window
    end
  end

  it "keeps the rules of accessibility in both themes and does not scroll sideways on a phone in any language", :aggregate_failures do
    sign_in_as(user)
    visit path
    opened.call
    expect(page).to have_css("body[data-theme=light]").and accessible

    emulate_screen(320, 800)
    expect(page).to accessible
    over = { "en" => overflow }
    dress_page
    expect(page).to accessible_when_dark

    %w[ lv ru ].each do |locale|
      user.update!(locale:)
      visit path
      over[locale] = overflow
    end
    expect(over).to eq("en" => [ 0, 0 ], "lv" => [ 0, 0 ], "ru" => [ 0, 0 ])
  end
end
