require "rails_helper"
require "open3"

# #156: the four schema files are written by Rails, never by hand.
# bin/schema-check builds db/schema.rb from the committed file and from the
# file of the base branch with the migrations of the branch, and holds the
# schema files of the Solid gems to what their install writes.
RSpec.describe "SchemaCheck" do
  def check(**settings)
    environment = { "SCHEMA_CHECK_BASE" => "HEAD", **settings.to_h { |name, value| [ "SCHEMA_CHECK_#{name.upcase}", value.to_s ] } }
    output, status = Open3.capture2e(environment, "bin/schema-check", chdir: Rails.root.to_s)
    [ status.exitstatus, output ]
  end

  # The checkout of GitHub takes one record, so the base branch is fetched first.
  it "runs in bin/ci, with the base branch at hand on GitHub", :aggregate_failures do
    steps = YAML.safe_load_file(Rails.root.join(".github/workflows/ci.yml"), aliases: true).dig("jobs", "ci", "steps").map { |step| step["run"].to_s }
    fetch = steps.index { |run| run.include?(%(git fetch --no-tags --depth=1 origin "+refs/heads/main:refs/remotes/origin/main")) }

    expect(Rails.root.join("config/ci.rb").read).to include(%(step "Schema: files as the generators write them", "bin/schema-check"))
    expect(fetch).to be < steps.index("bin/ci")
  end

  it "passes the schema files as the generators write them", :aggregate_failures do
    code, output = check

    expect(code).to eq(0)
    expect(output).to include("db/schema.rb is what the migrations make of HEAD",
                              "db/queue_schema.rb, db/cache_schema.rb and db/cable_schema.rb are as their gems install them")
  end

  it "refuses a schema changed by hand and a schema of a Solid gem that is not as its install writes it, and names both",
     :aggregate_failures do
    Dir.mktmpdir do |work|
      schema = Pathname(work).join("schema.rb")
      schema.write(Rails.root.join("db/schema.rb").read.sub(%(t.string "client_name", null: false), %(t.string "client_name")))
      solid = Pathname(work).join("solid").tap(&:mkpath)
      %w[ queue cache cable ].each { |name| FileUtils.cp(Rails.root.join("db/#{name}_schema.rb"), solid) }
      solid.join("queue_schema.rb").write(solid.join("queue_schema.rb").read.sub(%(t.string "queue_name", null: false), %(t.string "queue_name")))

      code, output = check(file: schema, solid:)

      expect(code).to eq(1)
      expect(output).to include(%(-    t.string "client_name", null: false), %(+    t.string "client_name"),
                                "#{schema} is not what the migrations of this branch make of db/schema.rb of HEAD",
                                "#{solid.join('queue_schema.rb')} is not what solid_queue")
    end
  end
end
