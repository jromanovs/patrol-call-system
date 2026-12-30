require "rails_helper"

# #198: the browser of the system examples is quit after every 40 examples,
# and at once when it is lost, so that the next example starts a new one.
RSpec.describe FreshBrowser do
  # The part of Capybara's Selenium driver the module stands in front of.
  let(:driver) do
    Class.new do
      attr_reader :quits
      attr_writer :lost

      def reset!
        raise Selenium::WebDriver::Error::InvalidSessionIdError, "invalid session id" if @lost
      end

      def quit
        @quits = quits.to_i + 1
        @lost = false
        @browser = nil
      end

      # A browser of its own window, as Chrome opens it: browser.manage.window.size.
      def browser
        @browser ||= Class.new do
          attr_accessor :size

          def initialize = (@size = [ 800, 600 ])
          def manage = self
          def window = self
        end.new
      end
    end.prepend(described_class).new
  end

  it "quits the browser after every #{described_class::EVERY} examples, and not before", :aggregate_failures do
    (described_class::EVERY - 1).times { driver.reset! }
    expect(driver.quits).to be_nil

    driver.reset!
    expect(driver.quits).to eq(1)

    described_class::EVERY.times { driver.reset! }
    expect(driver.quits).to eq(2)
  end

  it "has a browser ready between two files, a new one once the last has served #{described_class::BETWEEN_FILES} examples", :aggregate_failures do
    first = driver.ready
    (described_class::BETWEEN_FILES - 1).times { driver.reset! }
    expect(driver.ready).to be(first)

    driver.reset!
    expect(driver.ready).not_to be(first)
    expect(driver.quits).to eq(1)
  end

  # Rails sizes the window of the first browser alone, when it registers the
  # driver: [ 1440, 900 ] of spec/support/system.rb.
  it "gives a new browser the window of the first" do
    driver.browser.manage.window.size = [ 1440, 900 ]
    described_class::EVERY.times { driver.reset! }

    expect(driver.browser.manage.window.size).to eq([ 1440, 900 ])
  end

  it "quits a browser that is lost, fails the example where it was lost, and counts anew", :aggregate_failures do
    3.times { driver.reset! }
    driver.lost = true

    expect { driver.reset! }.to raise_error(Selenium::WebDriver::Error::InvalidSessionIdError)
    expect(driver.quits).to eq(1)

    (described_class::EVERY - 1).times { driver.reset! }
    expect(driver.quits).to eq(1)
    driver.reset!
    expect(driver.quits).to eq(2)
  end
end
