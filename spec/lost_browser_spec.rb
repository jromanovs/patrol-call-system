require "rails_helper"
require "rspec/core/sandbox"

# #224: under load a browser is still lost now and then; the system example
# in which it is lost runs once more with a new browser, and a second loss,
# or any other failure, fails it.
RSpec.describe LostBrowser do
  let(:lost) { Selenium::WebDriver::Error::InvalidSessionIdError.new("invalid session id") }

  # One example run in a group of its own, apart from this run, under the hook
  # as spec/support/system.rb sets it; what it did, whether it passed and what
  # the run said.
  def run_alone(body, teardown: nil)
    steps = []
    said = []
    passed = RSpec::Core::Sandbox.sandboxed do |config|
      config.around { |example| LostBrowser.repeat(example) }
      # Built by calls to the group, so that it reads as the group under test,
      # not as examples of this file.
      group = RSpec.describe("A page")
      group.let(:record) { steps << :record }
      group.after { teardown&.call(steps) }
      group.it("opens") { record && steps << :body && body.call(steps) }
      reporter = RSpec::Core::Reporter.new(config)
      reporter.register_listener(Struct.new(:said) { def message(note) = said << note.message }.new(said), :message)
      group.run(reporter)
    end
    [ passed, steps, said ]
  end

  it "runs an example once more when its browser is lost, with its records made anew, and says so" do
    body = ->(steps) { raise lost if steps.count(:body) == 1 }

    expect(run_alone(body)).to eq([ true, %i[ record body record body ], [ "Repeated with a new browser: A page opens" ] ])
  end

  it "fails an example whose browser is lost again" do
    expect(run_alone(->(_) { raise lost })).to eq([ false, %i[ record body record body ], [ "Repeated with a new browser: A page opens" ] ])
  end

  it "fails at once an example that fails on its own" do
    body = ->(_) { raise RSpec::Expectations::ExpectationNotMetError, "expected a sign" }

    expect(run_alone(body)).to eq([ false, %i[ record body ], [] ])
  end

  # As in a run of bin/ci: the example and its after hook both meet the lost browser.
  it "runs once more an example whose browser is lost among other errors" do
    body = ->(steps) { raise lost if steps.count(:body) == 1 }
    teardown = ->(steps) { raise lost if steps.count(:body) == 1 }

    expect(run_alone(body, teardown:).first(2)).to eq([ true, %i[ record body record body ] ])
  end
end
