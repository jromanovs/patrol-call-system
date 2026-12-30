require "axe-rspec"
require "capybara/selenium/driver"
require "capybara/selenium/driver_specializations/chrome_driver"

# System tests run in headless Chrome at the size of a dispatcher's screen,
# without sound: the strips of an SOS sound every few seconds, and the
# examples run on a machine where people work.
module SystemBrowser
  CHROME = { using: :headless_chrome, screen_size: [ 1440, 900 ] }.freeze
  OPTIONS = lambda do |options|
    options.add_argument("--mute-audio")
    # #324: since Chrome 159 a machine without a graphics card, as those of
    # GitHub are, gives the map no WebGL unless Chrome draws it in software.
    options.add_argument("--enable-unsafe-swiftshader")
  end

  # Chrome takes most of a second to start: it starts between two files, just
  # before one of system examples, so that the wait falls into no example. It
  # is not started with the run: headless Chrome is lost when it stands idle
  # for the minute the other examples take.
  def self.start
    ActionDispatch::SystemTestCase.driven_by(:selenium, **CHROME, &OPTIONS).use
    Capybara.current_session.driver.ready
    Capybara.use_default_driver
  end

  def self.before(group) = (start if group && group.metadata[:type] == :system)

  def self.example_group_finished(notification)
    return unless notification.group.top_level?

    groups = RSpec.world.ordered_example_groups
    before(groups[groups.index(notification.group) + 1])
  end
end

RSpec.configure do |config|
  config.before(:suite) do
    SystemBrowser.before(RSpec.world.ordered_example_groups.first)
    config.reporter.register_listener(SystemBrowser, :example_group_finished)
  end

  config.before(:each, type: :system) { driven_by(:selenium, **SystemBrowser::CHROME, &SystemBrowser::OPTIONS) }
end

# axe-core-rspec otherwise opens an empty window for each check, to put the
# answers of frames together: no page of the application has a frame.
Axe::Configuration.instance.legacy_mode = true

module SystemHelpers
  # As wide as the letters of a system font get, on macOS and on Linux.
  WIDE_FONT = "Verdana, 'DejaVu Sans'".freeze

  # The layout shifts of the load, read by layout_shifts.
  LAYOUT_SHIFTS = <<~JS
    const done = arguments[0]
    const name = (node) => node ? [ node.tagName, node.id, node.className ].filter(String).join(" ") : "gone"
    const box = (rect) => [ Math.round(rect.y), Math.round(rect.height) ]
    const found = []
    const read = (entries) => {
      for (const entry of entries) {
        if (entry.hadRecentInput) continue
        const moved = entry.sources.map((source) => [ name(source.node), box(source.previousRect), box(source.currentRect) ])
        found.push({ value: entry.value, at: Math.round(entry.startTime), moved })
      }
    }
    let still = 0
    const shifts = new PerformanceObserver((list) => { still = 0; read(list.getEntries()) })
    shifts.observe({ type: "layout-shift", buffered: true })
    new MutationObserver(() => { still = 0 }).observe(document, { subtree: true, childList: true, attributes: true, characterData: true })
    const element = document.querySelector("[data-controller~='map']")
    const ready = () => document.readyState === "complete" && document.fonts.status === "loaded" && window.Stimulus
      && (!element || Stimulus.getControllerForElementAndIdentifier(element, "map")?.map)
    const wait = () => {
      still = ready() ? still + 1 : 0
      if (still < 3) return requestAnimationFrame(wait)
      read(shifts.takeRecords())
      done(found)
    }
    requestAnimationFrame(wait)
  JS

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

  # The scroll bar takes 15 px of the window, as on Linux and Windows; the
  # letters are those of the page, or of the font given.
  def dress_page(font: nil)
    page.execute_script(<<~JS, "html { overflow-y: scroll } ::-webkit-scrollbar { width: 15px } #{"* { font-family: #{font} !important }" if font}")
      document.getElementById("dress")?.remove()
      document.head.append(Object.assign(document.createElement("style"), { id: "dress", textContent: arguments[0] }))
    JS
  end

  # What the page is wider than the window without its scroll bar by.
  def past_the_window = page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")

  # The rules of WCAG 2.1 A and AA that axe-core checks (SPECIFICATION.md 4.3).
  def accessible = be_axe_clean.according_to(:wcag2a, :wcag2aa, :wcag21a, :wcag21aa)

  # The page as drawn, in the colours of the dark theme: the server writes the
  # theme on the body (spec/requests/theme_spec.rb), and the stylesheet does
  # the rest. Of the rules, these two alone look at colours.
  def accessible_when_dark
    page.execute_script("document.body.dataset.theme = 'dark'")
    be_axe_clean.checking_only(:"color-contrast", :"link-in-text-block")
  end

  # A refresh of the page as a change of a call makes it (DYN-01).
  def refresh_page
    page.execute_script(<<~JS)
      document.addEventListener("turbo:morph", () => { document.documentElement.dataset.refreshed = "yes" }, { once: true })
      Turbo.session.refresh(location.href)
    JS
    expect(page).to have_css("html[data-refreshed]")
  end

  # The layout shifts of the load as a browser counts them for the page: those
  # within half a second of an input are left out. Each names the elements it
  # moved, with their top and height before and after, so that a failure on a
  # slower machine tells what moved. They are read once the page has loaded
  # with its fonts, its scripts have run, the map, if it has one, is in its
  # place, and nothing of the page has changed for three frames.
  def layout_shifts = page.evaluate_async_script(LAYOUT_SHIFTS)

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
# quit after every 40 examples, after 30 when a file has ended with them, and
# at once when it is lost; the next example starts a new one, with the window
# Rails gave the first when it registered the driver.
module FreshBrowser
  EVERY = 40
  BETWEEN_FILES = 30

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

  # Between two files: a browser that has not served its examples yet.
  def ready
    quit if @examples.to_i >= BETWEEN_FILES
    browser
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
