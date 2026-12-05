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
