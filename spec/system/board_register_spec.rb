require "rails_helper"

# #174: a dispatcher registers a call in the column of the board, by the
# keyboard alone, while the calls in progress and the map stay.
RSpec.describe "Registering a call in the column of the board" do
  include_context "without the seeded records"

  let(:dispatcher) { create(:user, locale: "en") }
  let!(:site) do
    create(:guarded_site, name: "Kekava Logistics Centre 12", number: "00090021", contract_number: "C-90021",
                          address: create(:address, full_address: "Rīgas iela 22, Ķekava, LV-2123", latitude: 56.9496, longitude: 24.1052))
  end

  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
    create(:alarm_call, guarded_site: create(:guarded_site, name: "Demo Shop 6"))
      .tap { |call| CallStep.new(call, dispatcher).dispatch(create(:patrol_car, call_sign: "P-15")) }
    create(:car_position, patrol_car: create(:patrol_car, call_sign: "P-103", position_source: :traccar), longitude: 24.1482)
    sign_in_as(dispatcher)
    visit root_path
    click_link "Register call"
  end

  def column = page.find("#calls-column")

  def type(*keys) = column.find("[role=combobox]").send_keys(*keys)

  it "registers an alarm and sends the nearest free car, by the keyboard alone", :aggregate_failures do
    expect(column).to have_css("#register-form [role=combobox]")
    expect(page).to have_css(".board-map").and have_css(".call-row", text: "Demo Shop 6")
    expect(page.evaluate_script("document.activeElement.getAttribute('role')")).to eq("combobox")

    page.send_keys("Kek")
    expect(column).to have_css("[role=option][aria-selected=true]", text: "00090021")
    page.send_keys(:enter)
    expect(column).to have_css(".site-chosen", text: "Kekava Logistics Centre 12")
    expect(column).to have_button("Register and dispatch P-103", disabled: true).and have_text("Choose the type of alarm to register")

    column.find("label", text: "Intrusion").click
    expect(column).to have_text("Priority: High").and have_button("Register and dispatch P-103", disabled: false)
    column.click_button("Register and dispatch P-103")

    expect(page).to have_text("Alarm call registered; P-103 dispatched to Kekava Logistics Centre 12")
    expect(page.find(".call-row", text: "Kekava Logistics Centre 12")).to have_text("P-103 sent")
  end

  it "tells the priority of the kind of call chosen: by the type of alarm, normal for a client call", :aggregate_failures do
    type("C-90021")
    expect(column).to have_css("[role=option]", text: "00090021")
    type(:enter)
    column.find("label", text: "Intrusion").click
    expect(column).to have_text("Priority: High")

    column.find("label", text: "Client call").click
    expect(column).to have_text("Priority: Normal").and have_button("Register", disabled: false)
    column.find("label", text: "Alarm").click
    expect(column).to have_text("Priority: High")
  end

  # #254: the browser checks the caller's phone when its field is left, in the
  # words of the server (DYN-09).
  it "tells a wrong phone of the caller at its field when the field is left", :aggregate_failures do
    type("C-90021")
    expect(column).to have_css("[role=option]", text: "00090021")
    type(:enter)
    column.find("label", text: "Client call").click
    column.fill_in("Caller phone", with: "2934").send_keys(:tab)

    expect(column.find("#call_caller_phone_error")).to have_text("Caller phone must be written as + and 8 to 15 digits, e.g. +37100000001")
    expect(column.find_field("Caller phone")["aria-invalid"]).to eq("true")
  end

  # #254: Edit puts the field of a fact in its place, labelled, with the focus.
  it "opens the time by Edit as a field with its label and hint, the focus in it", :aggregate_failures do
    type("C-90021")
    expect(column).to have_css("[role=option]", text: "00090021")
    type(:enter)
    column.find("summary", text: "Time received").click

    expect(page.evaluate_script("document.activeElement.id")).to eq("call_received_at")
    expect(column).to have_field("Time received").and have_no_css("summary", text: "Time received")
    expect(column).to have_text("Riga time, now or earlier, e.g. 01.10.2026 15:32")
  end

  # #254: the hint of a group of buttons looks as the hint of a field.
  it "draws the hints of the call types and of the alarm types as the hint of a field" do
    type("C-90021")
    expect(column).to have_css("[role=option]", text: "00090021")
    type(:enter)
    looks = %w[ call_kind_hint call_alarm_type_hint zone-hint ].map do |id|
      page.evaluate_script("(() => { const style = getComputedStyle(document.getElementById(#{id.to_json})); return [ style.color, style.fontSize ] })()")
    end

    expect(looks).to eq([ looks.last ] * 3)
  end

  it "keeps the form, and what was typed, over a refresh of the board" do
    type("Kek")
    expect(column).to have_css("[role=option]", text: "00090021")
    page.execute_script("Turbo.session.refresh(location.href)")
    sleep 0.5

    expect(column.find("input[role=combobox]").value).to eq("Kek")
  end

  it "closes the form by Cancel with a site chosen, and saves nothing", :aggregate_failures do
    type("C-90021")
    expect(column).to have_css("[role=option]", text: "00090021")
    type(:enter)
    expect(column).to have_css(".site-chosen")
    column.click_link("Cancel")

    expect(page).to have_link("Register call").and have_no_css("#register-form")
    expect(Call.where(guarded_site: site)).to be_empty
  end

  it "keeps the buttons at the bottom of a phone's window while the form scrolls", :aggregate_failures do
    emulate_screen(360, 740)
    visit root_path
    click_link "Register call"
    type("C-90021")
    expect(column).to have_css("[role=option]", text: "00090021")
    type(:enter)
    column.find("label", text: "Intrusion").tap { |label| label.scroll_to(label, align: :center) }.click
    bar = page.evaluate_script("document.querySelector('.register-actions').getBoundingClientRect().bottom")

    expect(bar).to be_within(1).of(page.evaluate_script("innerHeight"))
    expect(page.evaluate_script("document.documentElement.scrollWidth > innerWidth")).to be(false)
  end
end
