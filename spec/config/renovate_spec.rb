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

  # #241: Ruby 4 and openssl 4 are held until 21.12.2026; Renovate closes
  # their pull requests by itself, and offers them again once the rule goes.
  it "holds the major updates of Ruby and of openssl" do
    held = settings["packageRules"].select { |rule| rule["enabled"] == false && rule["matchUpdateTypes"] == [ "major" ] }

    expect(held.map { |rule| rule["matchDepNames"] || rule["matchPackageNames"] })
      .to include([ "ruby", "docker.io/library/ruby" ], [ "openssl" ])
  end

  # #161: the two sources of Node.js and of Ruby come in a pull request of
  # their own for a major version only. A minor version comes in the weekly
  # group, which takes both sources together; Node.js 26.15.0 came alone in
  # #240 and was missed for a week.
  it "groups Node.js and Ruby apart from the weekly group for a major version only" do
    groups = settings["packageRules"].select { |rule| rule.key?("groupName") }

    expect(groups.to_h { |rule| [ rule["groupName"], rule["matchUpdateTypes"] ] })
      .to eq("Node.js" => [ "major" ], "Ruby" => [ "major" ])
  end

  # #161: Renovate reads no version of an ARG that FROM uses with a suffix
  # (node:$NODE_VERSION-slim), and moved the checks alone to Node.js 26 and
  # Ruby 4. Rules of its own find them in the Dockerfile under the names of
  # the checks, so that one pull request moves both.
  it "finds the versions of Node.js and Ruby of the Dockerfile under the names of the checks", :aggregate_failures do
    dockerfile = Rails.root.join("Dockerfile").read
    managers = settings.fetch("customManagers", []).index_by { |manager| manager["depNameTemplate"] }
    found = managers.transform_values { |manager| manager["matchStrings"].flat_map { |pattern| dockerfile.scan(Regexp.new(pattern)) }.flatten }

    expect(managers.transform_values { |manager| manager.values_at("customType", "managerFilePatterns", "datasourceTemplate", "versioningTemplate") })
      .to eq("node" => [ "regex", [ "/^Dockerfile$/" ], "node-version", "node" ], "ruby" => [ "regex", [ "/^Dockerfile$/" ], "ruby-version", "ruby" ])
    expect(found).to eq("node" => [ dockerfile[/^ARG NODE_VERSION=(\S+)$/, 1] ], "ruby" => [ Rails.root.join(".ruby-version").read.strip ])
  end
end
