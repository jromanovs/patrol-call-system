require "rails_helper"

# The header on a phone, on a tablet and on a wide screen (4.3): nothing of it
# goes past the edge of the window, whatever the language, the font and the role.
RSpec.describe "The header" do
  include_context "without the seeded records"

  # As wide as the letters of a system font get, on macOS and on Linux.
  wide_font = "Verdana, 'DejaVu Sans'"

  def user(role, **facts) = create(:user, *(role unless role == :dispatcher), name: "Demo Dispatcher", **facts)

  # The scroll bar takes 15 px of the window, as on Linux and Windows.
  def open_page(path, font: nil)
    visit path
    page.execute_script("document.head.append(Object.assign(document.createElement('style'), { textContent: arguments[0] }))",
                        "html { overflow-y: scroll } ::-webkit-scrollbar { width: 15px } #{"* { font-family: #{font} !important }" if font}")
  end

  # What the page is wider than the window without its scroll bar by.
  def past_the_window = page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")

  # What is measured at a width: the page, what goes past the edge of the
  # window, the buttons smaller than 44 px, and whether the name stands whole
  # beside the first button after it.
  def measured(width)
    emulate_screen(width, 800)
    page.evaluate_script(<<~JS)
      (() => {
        const bar = document.querySelector(".header-bar")
        const buttons = [ ...bar.querySelectorAll(":scope > button") ].filter((button) => button.offsetWidth)
        const brand = bar.querySelector(".brand")
        const box = (part) => part.getBoundingClientRect()
        const after = buttons.map(box).find((button) => button.left > box(brand).left)
        return {
          past: [ ...bar.children ].filter((part) => part.offsetWidth && (box(part).left < 0 || box(part).right > document.documentElement.clientWidth)).map((part) => part.className),
          small: buttons.filter((button) => box(button).width < 44 || box(button).height < 44).map((button) => button.className),
          name: brand.scrollWidth <= brand.clientWidth && (!after || box(brand).right <= after.left),
          lines: new Set([ ...document.querySelectorAll(".main-menu li") ].filter((item) => item.offsetWidth).map((item) => box(item).top)).size,
          height: Math.round(box(bar).height)
        }
      })()
    JS
        .merge("width" => width, "page" => past_the_window)
  end

  def whole(width, lines: 0) = { "width" => width, "page" => 0, "past" => [], "small" => [], "name" => true, "lines" => lines, "height" => 56 }

  %w[ en lv ru ].each do |locale|
    { "the font of the system" => nil, "a wide font" => wide_font }.each do |font_name, font|
      it "stands whole at every width in #{locale} with #{font_name}", :aggregate_failures do
        sign_in_as(user(:administrator, locale:))
        open_page(calls_path, font:)

        [ 320, 360, 393, 767, 768, 1023 ].each { |width| expect(measured(width)).to eq(whole(width)) }
        # Letters so wide need 1024 px beside the scroll bar.
        [ font ? 1039 : 1024, 1280, 1440 ].each { |width| expect(measured(width)).to eq(whole(width, lines: 1)) }
      end

      it "stands whole for a crew and for a visitor in #{locale} with #{font_name}", :aggregate_failures do
        open_page(new_session_path, font:)
        [ 320, 768, 1280 ].each { |width| expect(measured(width)).to eq(whole(width)) }

        sign_in_as(user(:crew, patrol_car: create(:patrol_car), locale:))
        open_page(crew_path, font:)
        [ 320, 768, 1280 ].each { |width| expect(measured(width)).to eq(whole(width)) }
        expect(page).to have_no_css(".menu-button")
      end
    end
  end

  it "keeps the name of the system beside its buttons on a phone, for every role of the staff", :aggregate_failures do
    %i[ dispatcher administrator ].each do |role|
      sign_in_as(user(role, locale: "lv"))
      emulate_screen(320, 800)
      open_page(root_path)

      expect(page).to have_css(".brand", text: "Patrol Call System").and have_no_css(".brand .icon")
      expect(measured(320)).to eq(whole(320))
    end
  end

  # Down to 64 rem the sections open from the Menu button.
  [ 320, 768, 1023 ].each do |width|
    %w[ light dark ].each do |theme|
      it "opens the sections from the Menu button as a card at #{width} px in the #{theme} theme", :aggregate_failures do
        sign_in_as(user(:administrator, locale: "lv", theme:))
        emulate_screen(width, 800)
        open_page(calls_path)
        expect(page).to have_css(".menu-button").and have_no_css(".main-menu a")

        page.find(".menu-button").click
        card = page.find(".main-menu").rect
        expect(page.all(".main-menu a").map { |item| [ item.rect.x - card.x, item.rect.height ] }.uniq).to eq([ [ 1, 48 ] ])
        expect(page).to have_css(".main-menu a", count: 4).and have_css(".main-menu a[aria-current=page]", text: "Izsaukumi")
        expect([ card.x, card.width ]).to eq([ page.find(".menu-button").rect.x, 240 ])
        expect(card.y).to be_between(56, 64)
        expect(past_the_window).to eq(0)
        expect(page).to be_axe_clean.according_to(*%i[ wcag2a wcag2aa wcag21a wcag21aa ])

        page.send_keys(:escape)
        expect(page).to have_no_css(".main-menu a")
      end
    end
  end

  it "shows the sections in the header without a button from 64 rem", :aggregate_failures do
    sign_in_as(user(:dispatcher, locale: "lv"))
    emulate_screen(1024, 768)
    open_page(calls_path)

    expect(page).to have_no_css(".menu-button").and have_css(".main-menu a", count: 4).and have_css(".brand .icon")
  end

  # A tablet turned on its side with the card open.
  it "keeps an open card under the header when the window grows, and the sections in the header after it is closed", :aggregate_failures do
    sign_in_as(user(:dispatcher, locale: "lv"))
    emulate_screen(768, 1024)
    open_page(calls_path)
    page.find(".menu-button").click
    emulate_screen(1024, 768)

    card = page.find(".main-menu").rect
    expect([ card.x, card.width ]).to eq([ 24, 240 ])
    expect(card.y).to be_between(56, 64)

    # The Menu button has the focus and is not shown any more, so the key goes to the page.
    page.driver.browser.action.send_keys(:escape).perform
    expect(measured(1024)).to eq(whole(1024, lines: 1))
  end

  # The buttons beside the heading of a page go to the next line, and so do the
  # words of a button and of a cell.
  context "with records of the longest names" do
    let(:car) { create(:patrol_car, call_sign: "P-12") }
    let(:site) do
      create(:guarded_site, name: "Demo Shop with a Very Long Name in Purvciems 12", client_name: "Demo Trading House of the Northern District SIA",
                            address: create(:address, full_address: "Krišjāņa Valdemāra iela 145/147, Rīga, LV-1013"))
    end
    let(:call) do
      create(:alarm_call, guarded_site: site, priority: :critical, received_at: 2.hours.ago).tap do |call|
        step = CallStep.new(call, user(:dispatcher))
        step.dispatch(car)
        step.arrive
        step.close("false_alarm", nil)
      end
    end
    let(:paths) do
      [ root_path, calls_path, new_call_path, call_path(call), edit_call_path(call), new_call_cleanup_path, guarded_sites_path, new_guarded_site_path,
        guarded_site_path(site), edit_guarded_site_path(site), patrol_cars_path, new_patrol_car_path, patrol_car_path(car), addresses_path, statistics_path,
        users_path, new_user_path, tracking_path, settings_path, profile_path, edit_profile_picture_path, api_key_path ]
    end

    before do
      car
      create(:alarm_call, guarded_site: site, priority: :high)
      create(:user, :crew, patrol_car: car, name: "Demo Crew of the Northern District", email_address: "demo.crew.of.the.northern.district@example.com")
    end

    %w[ en lv ru ].each do |locale|
      { "the font of the system" => nil, "a wide font" => wide_font }.each do |font_name, font|
        it "lets no page scroll sideways at 320 px in #{locale} with #{font_name}", :aggregate_failures do
          sign_in_as(user(:administrator, locale:, email_address: "demo.dispatcher.of.the.city@example.com"))
          emulate_screen(320, 800)

          paths.each do |path|
            open_page(path, font:)
            expect([ path, past_the_window ]).to eq([ path, 0 ])
          end
        end
      end
    end
  end
end
