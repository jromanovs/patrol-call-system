require "rails_helper"
require "open3"

# The program that stands in for the alarm monitoring software (EXT-02,
# EXT-03): it sends one alarm to a running installation, and then the same
# alarm again. The board hears the call through Action Cable and a job, which
# the tests otherwise keep to their test adapters: here the cable runs in this
# process, as the server of the test does, and the job of the refresh runs
# when it is queued; no other job does, such as the build of a map.
RSpec.describe "The alarm sender" do
  include_context "without the seeded records"

  let(:system) { create(:external_system, name: "Demo Monitor") }
  let(:key) { system.issue_api_key }
  let(:url) { Capybara.current_session.server.base_url }

  around do |example|
    cable = ActionCable.server.config.cable
    ActionCable.server.config.cable = { "adapter" => "async" }
    ActionCable.server.restart
    ActiveJob::Base.queue_adapter.perform_enqueued_jobs = true
    ActiveJob::Base.queue_adapter.filter = [ Turbo::Streams::BroadcastStreamJob ]
    example.run
  ensure
    ActiveJob::Base.queue_adapter.perform_enqueued_jobs = false
    ActiveJob::Base.queue_adapter.filter = nil
    ActionCable.server.config.cable = cable
    ActionCable.server.restart
  end

  # The board as it is once its map is built, as in the other tests of the
  # board: a server of the checks has no map file.
  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
  end

  def run_sender(*arguments, key: self.key) = Open3.capture2e(Rails.root.join("bin/alarm-sender").to_s, *arguments, stdin_data: "#{key}\n")

  it "registers a call that appears on the open board without a reload, and the second sending creates nothing",
     :aggregate_failures do
    create(:guarded_site, name: "Demo Office 5", site_ref: "88-0417")
    sign_in_as(create(:user, locale: "en"))
    visit root_path
    page.execute_script("window.notReloaded = true")
    expect(page).to have_no_css("#calls-column .call-lead")

    output, status = run_sender(url, "88-0417", "A-2026-000417")

    call = Call.sole
    expect(output.lines.map(&:chomp)).to eq([ "First sending: 201, call #{call.id}, pending",
                                              "Second sending: 200, call #{call.id}, pending: the same call, nothing created" ])
    expect(status.exitstatus).to eq(0)
    expect(call).to have_attributes(origin: "system", external_system: system, external_id: "A-2026-000417")
    expect(page).to have_css("#calls-column .call-lead", text: "Demo Office 5")
    expect(page.evaluate_script("window.notReloaded")).to be(true)
  end

  it "says what went wrong and ends with 1 for a key that is refused", :aggregate_failures do
    output, status = run_sender(url, "88-0417", "A-2026-000418", key: "not-a-key")

    expect(output.lines.map(&:chomp))
      .to eq([ "First sending: 401, Send the API key of an active user: Authorization: Bearer <key>" ])
    expect(status.exitstatus).to eq(1)
  end

  it "says how it is used when an argument is missing", :aggregate_failures do
    output, status = run_sender(url)

    expect(output).to start_with("Usage: bin/alarm-sender URL SITE_REF [ALARM_NUMBER]")
    expect(status.exitstatus).to eq(2)
  end
end
