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
  end

  def column = page.find("#calls-column")

  it "registers an alarm and sends the nearest free car, by the keyboard alone", :aggregate_failures do
    visit root_path
    click_link "Register call"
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

  # The form opened at once by its address, a site chosen in it. What was
  # typed is kept over a refresh of the board.
  def choose_site(refreshed: false)
    visit root_path(register: 1)
    column.find("[role=combobox]").send_keys("C-90021")
    expect(column).to have_css("[role=option]", text: "00090021")
    refresh_page if refreshed
    expect(column.find("[role=combobox]").value).to eq("C-90021")
    column.find("[role=combobox]").send_keys(:enter)
    expect(column).to have_css(".site-chosen")
  end

  it "keeps what was typed over a refresh, tells the priority of the kind of call chosen and a wrong phone of the caller, keeps the " \
     "buttons in a phone's window, opens the time by Edit, and closes by Cancel, saving nothing", :aggregate_failures do
    choose_site(refreshed: true)
    expect(hint_looks.uniq.size).to eq(1)
    { "Intrusion" => "High", "Client call" => "Normal" }.each { |kind, priority| expect_priority(kind, priority) }
    expect(column).to have_button("Register", disabled: false)
    expect_phone_refused
    expect_priority("Alarm", "High")

    expect_buttons_in_the_window_of_a_phone
    expect_time_opened_by_edit
    column.click_link("Cancel")
    expect(page).to have_link("Register call").and have_no_css("#register-form")
    expect(Call.where(guarded_site: site)).to be_empty
  end

  def expect_priority(kind, priority)
    column.find("label", text: kind).click
    expect(column).to have_text("Priority: #{priority}")
  end

  # #254: the browser checks the caller's phone when its field is left, in the
  # words of the server (DYN-09).
  def expect_phone_refused
    column.fill_in("Caller phone", with: "2934").send_keys(:tab)
    expect(column.find("#call_caller_phone_error")).to have_text("Caller phone must be written as + and 8 to 15 digits, e.g. +37100000001")
    expect(column.find_field("Caller phone")["aria-invalid"]).to eq("true")
  end

  # The form scrolls under its buttons.
  def expect_buttons_in_the_window_of_a_phone
    emulate_screen(360, 740)
    column.find("label", text: "Intrusion").tap { |label| label.scroll_to(label, align: :center) }.click
    expect(page.evaluate_script("innerHeight - document.querySelector('.register-actions').getBoundingClientRect().bottom")).to be_within(1).of(0)
    expect(page.evaluate_script("document.documentElement.scrollWidth > innerWidth")).to be(false)
    emulate_screen(1440, 900)
  end

  # #254: Edit puts the field of a fact in its place, labelled, with the focus.
  def expect_time_opened_by_edit
    column.find("summary", text: "Time received").send_keys(:enter)
    expect(column).to have_field("Time received").and have_no_css("summary", text: "Time received")
    expect(page.evaluate_script("document.activeElement.id")).to eq("call_received_at")
    expect(column).to have_text("Riga time, now or earlier, e.g. 01.10.2026 15:32")
  end

  # #254: the hint of a group of buttons looks as the hint of a field.
  def hint_looks
    page.evaluate_script(<<~JS)
      [ "call_kind_hint", "call_alarm_type_hint", "zone-hint" ].map((id) => getComputedStyle(document.getElementById(id)))
        .map((style) => `${style.color} ${style.fontSize}`)
    JS
  end
end
