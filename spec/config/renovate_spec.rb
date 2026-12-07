require "rails_helper"

# #161: Renovate brings its weekly group of updates on Monday in Riga time. The
# Mend app runs this repository when Mend chooses; on 30.11 and 07.12.2026 no
# run fell in the four hours before 4 AM, so the whole of Monday is allowed.
RSpec.describe "RenovateSchedule" do
  let(:settings) { JSON.parse(Rails.root.join("renovate.json").read) }

  it "allows the whole of Monday in Riga time", :aggregate_failures do
    expect(settings.values_at("schedule", "timezone")).to eq([ [ "* * * * 1" ], "Europe/Riga" ])
    expect(settings["extends"]).not_to include("schedule:weekly")
  end
end
