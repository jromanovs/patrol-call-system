require "rails_helper"

# #156: the four schema files are written by Rails, never by hand.
# bin/schema-check builds db/schema.rb from the committed file and from the
# file of the base branch with the migrations of the branch, and holds the
# schema files of the Solid gems to what their install writes.
RSpec.describe "SchemaCheck" do
  # The check of the files as they are and that of spoiled copies, each with a
  # database of its own, run at the same time, once for the file.
  def self.outcomes
    @outcomes ||= yield
  end

  def outcomes
    self.class.outcomes do
      Dir.mktmpdir do |work|
        { faithful: {}, spoiled: spoiled(Pathname(work)) }
          .map { |name, settings| Thread.new { [ name, check(database: "patrol_schema_check_#{name}", **settings) ] } }
          .to_h(&:value)
      end
    end
  end

  def check(**settings)
    run_script(Rails.root.join("bin/schema-check"),
               env: { base: "HEAD", **settings }.to_h { |name, value| [ "SCHEMA_CHECK_#{name.upcase}", value.to_s ] })
  end

  # A column that lost its "null: false", in db/schema.rb and in the schema of
  # Solid Queue; the schemas of the other two gems as they are.
  def spoiled(work)
    FileUtils.cp(%w[ schema cache_schema cable_schema ].map { |name| Rails.root.join("db/#{name}.rb") }, work)
    { "schema.rb" => "client_name", "queue_schema.rb" => "queue_name" }.each do |file, column|
      work.join(file).write(Rails.root.join("db", file).read.sub(%(t.string "#{column}", null: false), %(t.string "#{column}")))
    end
    { file: work.join("schema.rb"), solid: work }
  end

  # The checkout of GitHub takes one record, so the base branch is fetched first.
  it "runs in bin/ci, with the base branch at hand on GitHub", :aggregate_failures do
    steps = YAML.safe_load_file(Rails.root.join(".github/workflows/ci.yml"), aliases: true).dig("jobs", "ci", "steps").map { |step| step["run"].to_s }
    fetch = steps.index { |run| run.include?(%(git fetch --no-tags --depth=1 origin "+refs/heads/main:refs/remotes/origin/main")) }

    expect(Rails.root.join("config/ci.rb").read).to include(%(step "Schema: files as the generators write them", "bin/schema-check"))
    expect(fetch).to be < steps.index("bin/ci")
  end

  it "passes the schema files as the generators write them", :aggregate_failures do
    outcome = outcomes[:faithful]

    expect(outcome.status).to eq(0)
    expect(outcome.message).to be_empty
    expect(outcome.printed).to include("db/schema.rb is what the migrations make of HEAD",
                                       "db/queue_schema.rb, db/cache_schema.rb and db/cable_schema.rb are as their gems install them")
  end

  it "refuses a schema changed by hand and a schema of a Solid gem that is not as its install writes it, and names both",
     :aggregate_failures do
    outcome = outcomes[:spoiled]

    expect(outcome.status).to eq(1)
    expect(outcome.printed).to include(%(-    t.string "client_name", null: false), %(+    t.string "client_name"))
    expect(outcome.printed).to include("/schema.rb is not what the migrations of this branch make of db/schema.rb of HEAD",
                                       "/queue_schema.rb is not what solid_queue")
  end
end
