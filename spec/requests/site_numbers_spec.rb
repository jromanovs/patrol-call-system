require "rails_helper"

# #167: a site has a number of its own, by the format the administrator sets;
# it stands before the name wherever a site is named.
RSpec.describe "The number of a site" do
  include_context "without the seeded records"

  let(:dispatcher) { create(:user) }
  let(:site) { create(:guarded_site, name: "Warehouse No. 3", number: "00000021") }

  before { sign_in_as(dispatcher) }

  def error_at(field)
    response.parsed_body.at_css("##{field}")&.then { |input| response.parsed_body.at_css("##{input['aria-describedby'].split.last}") }&.text
  end

  def saved(number) = post guarded_sites_path, params: { guarded_site: attributes_for(:guarded_site).merge(number:, address_id: site.address_id) }

  describe "the form of a site" do
    it "refuses a site without a number, with a number in use or one that does not fit, at the field", :aggregate_failures do
      saved("")
      expect(response).to have_http_status(:unprocessable_content)
      expect(error_at("guarded_site_number")).to eq("Number is required: 8 signs as in 99999999, 9 a figure, A a letter")

      saved(site.number)
      expect(error_at("guarded_site_number")).to eq("Number 00000021 is in use")

      saved("2100")
      expect(error_at("guarded_site_number")).to eq("Number does not fit: 8 signs as in 99999999, 9 a figure, A a letter")
      expect(response.parsed_body.at_css("#guarded_site_number")["autofocus"]).to eq("autofocus")
    end

    it "shows the hint of the format, the administrator's own words when there are some", :aggregate_failures do
      get new_guarded_site_path
      expect(response.parsed_body.at_css("#guarded_site_number_hint").text).to eq("8 signs as in 99999999, 9 a figure, A a letter")

      Setting.current.update!(site_number_hint: "Eight figures, e.g. 00000042")
      get new_guarded_site_path
      expect(response.parsed_body.at_css("#guarded_site_number_hint").text).to eq("Eight figures, e.g. 00000042")
    end

    it "takes the format changed in the settings for new numbers and keeps the existing ones", :aggregate_failures do
      site
      Setting.current.update!(site_number_mask: "AAA-9999")

      expect { saved("RIG-0042") }.to change(GuardedSite, :count).by(1)
      saved("00000042")
      expect(error_at("guarded_site_number")).to eq("Number does not fit: 8 signs as in AAA-9999, 9 a figure, A a letter")

      patch guarded_site_path(site), params: { guarded_site: { name: "Warehouse No. 4" } }
      expect([ response, site.reload.number ]).to match([ redirect_to(guarded_site_path(site)), "00000021" ])
    end
  end

  describe "the settings" do
    before { sign_in_as(create(:user, :administrator)) }

    it "keep the mask and the hint of the number", :aggregate_failures do
      patch settings_site_numbers_path, params: { site_number_mask: "AAA-9999", site_number_hint: "Three letters and four figures" }

      expect(response).to redirect_to(settings_path)
      expect(flash[:notice]).to eq("A site number is now 8 signs as in AAA-9999")
      expect(Setting.current.attributes.slice("site_number_mask", "site_number_hint"))
        .to eq("site_number_mask" => "AAA-9999", "site_number_hint" => "Three letters and four figures")
    end

    it "refuses a mask with another sign, an empty one or one longer than 20 signs, at the field", :aggregate_failures do
      [ "99-XX", "", "9" * 21 ].each do |mask|
        patch settings_site_numbers_path, params: { site_number_mask: mask, site_number_hint: "" }

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body.at_css("#site-number-mask-error").text)
          .to eq("Use 9 for a figure, A for a letter, and hyphen, dot, slash and space, 1 to 20 signs")
      end
      expect(Setting.current.site_number_mask).to eq("99999999")
    end
  end

  describe "where a site is named" do
    let(:car) { create(:patrol_car, call_sign: "P-12") }
    let!(:call) { create(:alarm_call, guarded_site: site) }

    it "stands before the name on the board, in the lists, in the panel of a call and on the map", :aggregate_failures do
      get root_path
      expect(response.parsed_body.at_css(".call-lead .site-number").text).to eq("00000021")

      get guarded_sites_path
      expect(response.parsed_body.at_css("table.data-table tbody td").text.squish).to eq("00000021")

      get calls_path(call: call.id)
      expect(response.parsed_body.at_css("tr.call-line a.call-link").text.squish).to eq("00000021 Warehouse No. 3")
      expect(response.parsed_body.at_css("#call-panel h2").text.squish).to eq("00000021 Warehouse No. 3")

      expect(MapMarker.for([ site ]).first.number).to eq("00000021")
    end

    it "stands before the name on the crew's screen" do
      CallStep.new(call, dispatcher).dispatch(car)
      sign_in_as(create(:user, :crew, patrol_car: car))
      get crew_path

      expect(response.parsed_body.at_css(".crew-call .site-number").text).to eq("00000021")
    end

    it "finds a site by its number or a part of it in the lists and in the choice of the form of a call", :aggregate_failures do
      create(:guarded_site, name: "Demo Shop", number: "00000099")

      get guarded_sites_path(q: "0021")
      expect(response.parsed_body.css("table a.thing-link").map(&:text)).to eq([ "Warehouse No. 3" ])
      get calls_path(q: "00000021")
      expect(response.parsed_body.css("tr.call-line").size).to eq(1)
      expect(GuardedSite.starting("0000002").map(&:name)).to eq([ "Warehouse No. 3" ])
    end

    it "is given by the API with the site and with the call", :aggregate_failures do
      expect(api_get(api_v1_site_path(site), user: dispatcher)["number"]).to eq("00000021")
      expect(api_get(api_v1_call_path(call), user: dispatcher)["site"]).to include("number" => "00000021")
    end
  end

  it "gives every site that existed before a number by the default format, in the order of creation" do
    first = create(:guarded_site, created_at: 2.days.ago)
    second = create(:guarded_site, created_at: 1.day.ago)
    require Rails.root.join("db/migrate/20261206100000_add_number_to_guarded_sites")
    ActiveRecord::Base.connection.execute(AddNumberToGuardedSites::NUMBERING)

    expect([ first, second ].map { |each| each.reload.number }).to eq(%w[ 00000001 00000002 ])
  end
end
