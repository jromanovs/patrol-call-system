require "axe-rspec"
require "capybara/selenium/driver"
require "capybara/selenium/driver_specializations/chrome_driver"

# System tests run in headless Chrome at the size of a dispatcher's screen,
# without sound: the strips of an SOS sound every few seconds, and the
# examples run on a machine where people work.
RSpec.configure do |config|
  config.before(:each, type: :system) do
    driven_by :selenium, using: :headless_chrome, screen_size: [ 1440, 900 ] do |options|
      options.add_argument("--mute-audio")
      # #324: since Chrome 159 a machine without a graphics card, as those of
      # GitHub are, gives the map no WebGL unless Chrome draws it in software.
      options.add_argument("--enable-unsafe-swiftshader")
    end
  end
end

module SystemHelpers
  # The session cookie the sign-in would set, set straight in the browser:
  # the sign-in form needs a solved ALTCHA task, and it has a test of its own.
  def sign_in_as(user)
    session = user.sessions.create!
    jar = ActionDispatch::TestRequest.create.cookie_jar
    jar.signed[:session_id] = session.id
    visit "/up"
    page.driver.browser.manage.add_cookie(name: "session_id", value: jar[:session_id])
  end

  # The window of a phone or of a tablet: a window of Chrome itself is never
  # so narrow. The size goes back with the example.
  def emulate_screen(width, height)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width:, height:, deviceScaleFactor: 1, mobile: false)
  end

  # USR-09: a visitor's page follows the colour scheme of the browser.
  def prefer_colour_scheme(scheme)
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia",
                                    features: [ { name: "prefers-color-scheme", value: scheme } ])
  end
end

RSpec.configure do |config|
  config.include SystemHelpers, type: :system
  config.after(:each, type: :system) { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }
end

# Capybara 3.40.0 ends every example by clearing the cookies of all origins
# with Storage.clearDataForOrigin and the origin "*", which Chrome 158 refuses
# as no valid URL. Its cookies are then cleared by Network.clearBrowserCookies;
# the application keeps nothing else in the browser.
module ChromeResetOfCookies
  def reset!
    super
  rescue Selenium::WebDriver::Error::InvalidArgumentError => error
    raise unless error.message.include?("* is not a valid URL")

    execute_cdp("Network.clearBrowserCookies")
  end
end

Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeResetOfCookies)

# #198: headless Chrome 158 on macOS ends its browser process now and then,
# after 85 to 90 system examples of one run: the log of chromedriver says
# "Unable to receive message from renderer" and the helpers of Chrome "No
# rendezvous client, terminating process (parent died?)", and macOS keeps no
# report of the end. Every later example of the run failed. The browser is
# quit after every 40 examples, and at once when it is lost; the next example
# starts a new one, with the window Rails gave the first when it registered
# the driver.
module FreshBrowser
  EVERY = 40

  def reset!
    super
    @examples = @examples.to_i + 1
    @window ||= @browser&.manage&.window&.size
    quit if @examples >= EVERY
  rescue Selenium::WebDriver::Error::InvalidSessionIdError
    quit
    raise
  end

  def quit
    @examples = 0
    super
  end

  def browser
    return super if @browser || @window.nil?

    super.tap { |fresh| fresh.manage.window.size = @window }
  end
end

Capybara::Selenium::Driver::ChromeDriver.prepend(FreshBrowser)

# #224: under load headless Chrome is still lost now and then (#198), and the
# example in which it is lost fails with no defect in the code. That example
# runs once more, with a new browser and its records made anew; a second loss,
# or any other failure, fails it as before.
module LostBrowser
  def self.repeat(example)
    example.run
    return unless lost?(example.exception)

    Capybara.current_session.quit
    example.reporter.message("Repeated with a new browser: #{example.full_description}")
    # What RSpec keeps of the first run: its failure and the values of let.
    # The wrapper an around hook gets passes on no display_exception=.
    example.example.display_exception = nil
    example.example_group_instance.__send__(:__init_memoized)
    example.run
  end

  # The browser is lost in the example, in its hooks, or in both at once.
  def self.lost?(error)
    return true if error.is_a?(Selenium::WebDriver::Error::InvalidSessionIdError)

    error.respond_to?(:all_exceptions) && error.all_exceptions.any? { |each| lost?(each) }
  end
end

RSpec.configure do |config|
  config.around(:each, type: :system) { |example| LostBrowser.repeat(example) }
end
