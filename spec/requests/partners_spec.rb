require "rails_helper"

RSpec.describe "Partners (PRT-01 ... PRT-09)" do
  include_context "without the seeded records"

  let(:administrator) { create(:user, :administrator) }
  let(:fields) { { name: "Demo Security Two", registration_number: "40000000002", base_url: "https://two.example.test", cooperation: "site_list" } }

  def panel = response.parsed_body.at_css("#thing-panel")

  def rows = response.parsed_body.css("table.data-table tbody tr").map { |row| row.css("td").map { |cell| cell.text.squish } }

  def facts = panel.css("dl.details > div").to_h { |fact| [ fact.at_css("dt").text.squish, fact.at_css("dd").text.squish ] }

  context "when signed in as the administrator" do
    before { sign_in_as(administrator) }

    it "opens from the account menu, among the pages of running the system" do
      get root_path

      expect(response.parsed_body.at_css("#account-menu ul[aria-labelledby='account-administration'] a[href='#{partners_path}']")
        .text.squish).to eq("Partners")
    end

    it "says what to do when there is no partner yet" do
      get partners_path

      expect(response.parsed_body.at_css(".empty-list").text.squish)
        .to eq("No partner yet. Add another security company with New partner; each of you then gives the other a key.")
    end

    it "adds a partner with every rule off, and shows our key and secret for it once (PRT-01)", :aggregate_failures do
      post partners_path, params: { partner: fields }
      partner = Partner.sole
      follow_redirect!

      expect(partner).to have_attributes(shared_fields: [], returned_fields: [], accepts_calls: false, cooperation: "site_list")
      key = panel.at_css("#partner-key").text.strip
      expect(Partner.by_key(key)).to eq([ partner, :current ])
      expect(panel.at_css("#partner-secret").text.strip).to eq(partner.inbound_secret)
      expect(panel.at_css(".key-box").text.squish).not_to include("issued before")
      get partners_path(partner: partner.id)
      expect(panel.at_css("#partner-key")).to be_nil
    end

    it "refuses a wrong registration number and address at their fields (PRT-02)", :aggregate_failures do
      create(:partner, registration_number: "40000000002")
      post partners_path, params: { partner: fields.merge(base_url: "http://two.example.test") }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.css(".field-error").map { |error| error["id"] })
        .to contain_exactly("partner_registration_number_error", "partner_base_url_error")
      expect(Partner.count).to eq(1)
    end

    it "lists each partner with its cooperation and whether the exchange works, searched and narrowed", :aggregate_failures do
      create(:partner, :ready, name: "Demo Security Two", cooperation: :site_list)
      create(:partner, name: "Sample Guard Ltd", active: false)
      get partners_path

      expect(rows).to eq([ [ "Demo Security Two", "By site list", "Works" ],
                           [ "Sample Guard Ltd Inactive", "By occurrence", "Stopped" ] ])
      get partners_path(q: "4000")
      expect(rows.size).to eq(2)
      get partners_path(state: "inactive")
      expect(rows.map(&:first)).to eq([ "Sample Guard Ltd Inactive" ])
    end

    it "tells of a partner in the part Partner, with rules that do not meet (PRT-09)", :aggregate_failures do
      partner = create(:partner, :ready, name: "Demo Security Two", cooperation: :site_list, requires_photo: true,
                                         their_rules: { "accepts_calls" => true, "returned_fields" => [] })
      create(:site_share, partner:)
      get partners_path(partner: partner.id)

      expect(panel.css(".tabs a").map { |tab| tab.text.squish }).to eq([ "Partner", "We give", "We return" ])
      expect(facts).to include("Installation" => "https://two.example.test", "Cooperation" => "By site list: 1 of our sites",
                               "Takes our calls" => "Yes", "We take its calls" => "No", "Last message" => "None yet")
      expect(panel.at_css(".mismatch").text.squish).to eq("We require a photo; its rules return no photos")
      expect(panel.css(".panel-bar .button").map { |button| button.text.squish }).to eq([ "Edit", "Issue a new key", "Make inactive" ])
    end

    it "saves what we give and what we return, and sends the rules to the partner (PRT-03, PRT-04)", :aggregate_failures do
      partner = create(:partner, :ready)
      patch partner_path(partner, part: "give"),
            params: { partner: { shared_fields: [ "", "site_name", "access_notes" ], accept_minutes: "5", requires_photo: "1" } }
      expect(response).to redirect_to(partners_path(partner: partner.id, part: "give"))
      patch partner_path(partner, part: "return"), params: { partner: { accepts_calls: "1", returned_fields: [ "", "photos" ] } }

      expect(partner.reload).to have_attributes(shared_fields: %w[ site_name access_notes ], accept_minutes: 5, requires_photo: true,
                                                accepts_calls: true, returned_fields: %w[ photos ])
      expect(partner.outbound_events.pluck(:kind)).to eq(%w[ partner.rules partner.rules ])
    end

    it "chooses the sites of the list of a partner by site list (PRT-07)", :aggregate_failures do
      partner = create(:partner, :ready, cooperation: :site_list)
      shop, office = create(:guarded_site, name: "Demo Shop 14"), create(:guarded_site, name: "Demo Office 3")
      get edit_partner_list_path(partner)
      expect(response.parsed_body.css("input[type=checkbox][name='site_ids[]']").size).to eq(2)

      patch partner_list_path(partner), params: { site_ids: [ shop.id.to_s ] }
      expect(partner.listed_sites).to eq([ shop ])
      patch partner_list_path(partner), params: { site_ids: [ office.id.to_s ] }
      expect(partner.reload.listed_sites).to eq([ office ])
      expect(partner.outbound_events.order(:id).pluck(:kind).last(3)).to eq(%w[ site.shared site.withdrawn site.shared ])
    end

    it "issues a new key, shown once, without stopping the exchange (PRT-06)", :aggregate_failures do
      partner = create(:partner)
      old_key, = partner.issue_key
      post key_partner_path(partner)
      follow_redirect!

      expect(Partner.by_key(panel.at_css("#partner-key").text.strip)).to eq([ partner, :current ])
      expect(Partner.by_key(old_key)).to eq([ partner, :previous ])
      expect(panel.at_css(".key-box").text.squish)
        .to include("The key and secret issued before stay valid until the partner's first message with these.")
    end

    it "makes a partner inactive, and keeps one that exchanged, saying why (PRT-08, BR-9)", :aggregate_failures do
      partner = create(:partner)
      create(:partner_site, partner:)
      patch partner_path(partner), params: { partner: { active: "0" } }
      expect(partner.reload.active).to be(false)

      delete partner_path(partner)
      expect(flash[:alert]).to eq("Partner has exchanged with us and cannot be deleted; make it inactive instead")
    end
  end

  it "is the administrator's only" do
    sign_in_as(create(:user, :supervisor))
    get partners_path

    expect(flash[:alert]).to eq("Not allowed for your role")
  end
end
