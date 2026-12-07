require "rails_helper"

# #174: a call is registered in the column of the board, the board and the
# map staying, and the nearest free car is sent with it in one request.
RSpec.describe "Registering a call in the column of the board" do
  include_context "without the seeded records"

  let(:site) do
    create(:guarded_site, name: "Kekava Logistics Centre 12", number: "00090021", contract_number: "C-90021", district: :north,
                          address: create(:address, full_address: "Rīgas iela 22, Ķekava, LV-2123", latitude: 56.9496, longitude: 24.1052))
  end
  let(:car) { create(:patrol_car, call_sign: "P-103", district: :north) }
  let(:fields) { { kind: "alarm", guarded_site_id: site.id, alarm_type: "intrusion", sensor_zone: "3" } }

  before do
    sign_in_as(create(:user))
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: false))
  end

  def page = response.parsed_body

  def frame = { "Turbo-Frame" => "register" }

  it "opens Register call in the frame of the column, which keeps the form over a refresh of the board", :aggregate_failures do
    get root_path
    expect(page.at_css("turbo-frame#register a[href='#{new_call_path}']")["data-turbo-frame"]).to eq("register")

    get new_call_path, headers: frame
    form = page.at_css("turbo-frame#register form[action='#{calls_path}']")
    expect(page.at_css("turbo-frame#register #register-form[data-controller=register]")).to be_present
    expect(form.at_css("input[role=combobox][aria-autocomplete=list][autofocus]")["aria-controls"]).to eq("site-options")
    expect(form.css("input[name='call[alarm_type]'][type=radio]").map { |type| [ type["value"], type["checked"] ] })
      .to eq(AlarmCall.alarm_types.keys.map { |type| [ type, nil ] })
    expect(page.at_css("turbo-frame#register a[href='#{root_path}'][data-turbo-frame=_top]").text.squish).to eq("Cancel")
  end

  # #254: the column is the only form that registers a call, so it holds what
  # the former page held: a label and a hint at every field (DSP-04), and the
  # caller's phone checked in the browser in the words of the server (DYN-09).
  describe "what the form says of its fields" do
    let(:form) { get(new_call_path, headers: frame) && page.at_css("turbo-frame#register form") }

    it "gives every field a label and a hint (DSP-04)" do
      expect(fields_without_label_or_hint(form)).to eq([])
    end

    it "checks the caller's phone in the browser as the server does (DYN-09)", :aggregate_failures do
      expect(form["data-controller"].split).to include("check")
      expect(form.at_css("#call_caller_phone")["data-check-message"])
        .to eq("Caller phone must be written as + and 8 to 15 digits, e.g. +37100000001")
    end
  end

  describe "the sites that match what is typed" do
    def options(text)
      get search_guarded_sites_path(q: text), headers: frame
      page.css("[role=option]")
    end

    it "matches a number, a name or an address from the start of a word, and names what it found", :aggregate_failures do
      site
      create(:guarded_site, name: "Demo Pharmacy", number: "00090031", contract_number: "C-90031", address: create(:address, full_address: "Kekavas iela 3, Rīga"))
      create(:guarded_site, :suspended, name: "Kekava Closed Shop")

      expect(options("kek").map { |option| option.at_css(".site-number").text }).to eq(%w[ 00090021 00090031 ])
      expect(options("90021").map { |option| option["data-site"] }).to eq([ site.id.to_s ])
      expect(options("ava").size).to eq(0)
      expect(options("Kekava Log").first.text.squish).to include("00090021", "Kekava Logistics Centre 12", "Rīgas iela 22, Ķekava, LV-2123")
    end

    it "says in its row that a site has an active call" do
      create(:alarm_call, guarded_site: site).tap { |call| CallStep.new(call, create(:user)).dispatch(create(:patrol_car, call_sign: "P-07")) }

      expect(options("Kekava").first.at_css(".site-busy").text.squish).to eq("Has an active call: P-07 sent")
    end

    it "carries the free car each site would be offered, for the main button" do
      site
      create(:car_position, patrol_car: car, latitude: 56.9496, longitude: 24.1482)

      expect(options("Kekava").first.to_h.slice("data-car", "data-car-sign")).to eq("data-car" => car.id.to_s, "data-car-sign" => "P-103")
    end

    it "says what was looked for when nothing matches" do
      get search_guarded_sites_path(q: "Kalnciema 999"), headers: frame

      expect(page.at_css(".site-none").text.squish).to eq("No site matches \"Kalnciema 999\". Look for a number, a name or a street.")
    end
  end

  describe "the registration" do
    it "registers the call and sends the car in one request", :aggregate_failures do
      post calls_path, params: { call: fields, column: "1", dispatch_car_id: car.id }

      call = AlarmCall.last
      expect([ call.status, call.patrol_car, car.reload.status ]).to eq([ "dispatched", car, "dispatched" ])
      expect(response).to redirect_to(root_path)
      expect(flash[:notice]).to eq("Alarm call registered; P-103 dispatched to Kekava Logistics Centre 12")
    end

    it "registers the call and leaves it waiting, with the message of today, when the car was sent elsewhere meanwhile",
       :aggregate_failures do
      CallStep.new(create(:alarm_call), create(:user)).dispatch(car)
      post calls_path, params: { call: fields, column: "1", dispatch_car_id: car.id }

      expect(AlarmCall.last).to have_attributes(guarded_site: site, status: "pending")
      expect([ flash[:notice], flash[:alert] ]).to eq([ "Alarm call registered", "Car P-103 is not available" ])
    end

    it "saves the call without a zone that is not accepted, and says so" do
      post calls_path, params: { call: fields.merge(sensor_zone: "120"), column: "1" }

      expect([ AlarmCall.last.sensor_zone, flash[:notice] ])
        .to eq([ nil, "Alarm call registered without a zone: zone 120 is not accepted, zones are 1 to 99" ])
    end

    it "opens the dialog of the cars on the board for Other car", :aggregate_failures do
      post calls_path, params: { call: fields, column: "1", then: "choose" }

      call = AlarmCall.last
      expect(response).to redirect_to(root_path(dispatch: call.id))
      follow_redirect!
      expect(page.at_css("turbo-frame#modal")["src"]).to eq(new_call_dispatch_path(call))
    end

    it "shows the form again in the column, with its refusal, when no type is chosen", :aggregate_failures do
      post calls_path, params: { call: fields.except(:alarm_type), column: "1" }, headers: frame

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.at_css("turbo-frame#register .error-summary, turbo-frame#register .field-error")).to be_present
      expect(Call.count).to eq(0)
    end

    # #254, ADD-06: the time is a fact with Edit until it is refused.
    it "opens the field of a refused time, with its message at it", :aggregate_failures do
      post calls_path, params: { call: fields.merge(received_at: 1.hour.from_now.strftime("%Y-%m-%dT%H:%M")), column: "1" },
                       headers: frame

      expect(page.at_css("details[open] #call_received_at")&.to_h&.slice("aria-invalid", "aria-describedby"))
        .to eq("aria-invalid" => "true", "aria-describedby" => "call_received_at_hint call_received_at_error")
      expect(page.at_css("details[open] #call_received_at_error.field-error")&.text).to eq("Time received cannot be in the future")
    end

    # #254: a refused form keeps the priority as it was asked for: by the type
    # unless one was chosen, so that another type still gives its own.
    it "keeps the priority by the type after a refusal, and tells it", :aggregate_failures do
      post calls_path, params: { call: fields.merge(priority: "", received_at: 1.day.from_now.strftime("%Y-%m-%dT%H:%M")), column: "1" },
                       headers: frame

      expect(page.at_css("#call_priority option[selected]")&.[]("value")).to be_nil
      expect(page.at_css(".register-facts details:not([open]) summary").text.squish).to eq("Priority: High Edit")
    end

    it "keeps a chosen priority open in its field after a refusal" do
      post calls_path, params: { call: fields.merge(priority: "critical", received_at: 1.day.from_now.strftime("%Y-%m-%dT%H:%M")), column: "1" },
                       headers: frame

      expect(page.at_css("details[open] #call_priority option[selected]")&.[]("value")).to eq("critical")
    end
  end
end
