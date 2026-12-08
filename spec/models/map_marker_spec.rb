require "rails_helper"

RSpec.describe MapMarker do
  include_context "without the seeded records"

  # HND-03, BR-27: a call taken from a partner is marked at the partner's
  # coordinates and named by what the partner's rules let its people see.
  describe "the mark of a call taken from a partner" do
    def taken(site)
      Call.create!(type: "AlarmCall", origin: :partner, alarm_type: :intrusion, priority: :high, latitude: 56.9561,
                   longitude: 24.1235, site_copy: { "address_text" => "Tērbatas iela 71, Rīga, LV-1001", **site })
          .tap { |call| create(:handover, call:, partner: create(:partner, name: "Demo Security One"), direction: :received) }
    end

    it "is named by the partner's number of the site, at the partner's coordinates", :aggregate_failures do
      marker = described_class.new(site: nil, call: taken("number" => "00014177", "name" => "Demo Warehouse 7"))

      expect([ marker.number, marker.position, marker.kind ]).to eq([ "00014177", [ 24.1235, 56.9561 ], nil ])
      # HND-03, #278: the name of the mark says which partner the call is from.
      expect(marker.label).to eq("Demo Warehouse 7, high call from Demo Security One, waiting for a car")
    end

    it "is named by the street of the address the partner gave when its rules give no number" do
      expect(described_class.new(site: nil, call: taken({})).number).to eq("Tērbatas iela 71")
    end
  end
end
