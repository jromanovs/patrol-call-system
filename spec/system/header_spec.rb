require "rails_helper"

# The header on a phone, on a tablet and on a wide screen (4.3): nothing of it
# goes past the edge of the window, whatever the language, the font and the
# role. That no page scrolls sideways at 320 px is checked with each screen
# (spec/support/main_screen.rb).
RSpec.describe "The header" do
  include_context "without the seeded records"

  def user(role, **facts) = create(:user, *(role unless role == :dispatcher), name: "Demo Dispatcher", **facts)

  def open_page(path)
    visit path
    dress_page
  end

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
          width: #{width},
          page: document.documentElement.scrollWidth - document.documentElement.clientWidth,
          past: [ ...bar.children ].filter((part) => part.offsetWidth && (box(part).left < 0 || box(part).right > document.documentElement.clientWidth)).map((part) => part.className),
          small: buttons.filter((button) => box(button).width < 44 || box(button).height < 44).map((button) => button.className),
          name: brand.scrollWidth <= brand.clientWidth && (!after || box(brand).right <= after.left),
          lines: new Set([ ...document.querySelectorAll(".main-menu li") ].filter((item) => item.offsetWidth).map((item) => box(item).top)).size,
          height: Math.round(box(bar).height)
        }
      })()
    JS
  end

  def whole(width, lines: 0) = { "width" => width, "page" => 0, "past" => [], "small" => [], "name" => true, "lines" => lines, "height" => 56 }

  # lines: those of the sections at each width. All of them are measured in
  # wide letters; in those of the system, where every text is narrower, the
  # narrowest window and the narrowest one with the sections in the header.
  def expect_whole(path, lines)
    visit path
    { SystemHelpers::WIDE_FONT => lines, nil => lines.slice(320, 1024) }.each do |font, asked|
      dress_page(font:)
      expect(asked.keys.map { |width| measured(width) }).to eq(asked.map { |width, count| whole(width, lines: count) })
    end
  end

  it "stands whole at every width in every language, for a visitor, an administrator and a crew", :aggregate_failures do
    narrow = [ 320, 360, 393, 767, 768, 1023 ].index_with(0)
    expect_whole(new_session_path, narrow.slice(320, 768).merge(1280 => 0))
    members = [ user(:administrator), user(:crew, patrol_car: create(:patrol_car)) ]

    %w[ en lv ru ].each do |locale|
      members.each { |member| member.update!(locale:) }
      sign_in_as(members.first)
      expect_whole(calls_path, narrow.merge([ 1024, 1119, 1120, 1280, 1440 ].index_with(1)))

      sign_in_as(members.last)
      expect_whole(crew_path, narrow.slice(320, 768).merge(1280 => 0))
      expect(page).to have_no_css(".menu-button")
    end
  end

  # Down to 64 rem the sections open from the Menu button. The last window is
  # that of a tablet turned on its side with the card open.
  it "opens the sections from the Menu button as a card at 320, 768 and 1023 px, and shows them without a button from 64 rem, " \
     "an open card under it", :aggregate_failures do
    sign_in_as(user(:administrator, locale: "lv", theme: "light"))
    open_page(calls_path)

    [ 320, 768, 1023 ].each do |width|
      emulate_screen(width, 800)
      expect(page).to have_css(".menu-button").and have_no_css(".main-menu a")
      page.find(".menu-button").click
      expect_card

      page.send_keys(:escape)
      expect(page).to have_no_css(".main-menu a")
    end

    page.find(".menu-button").click
    expect(page).to accessible_when_dark
    expect_open_card_when_turned
  end

  def expect_open_card_when_turned
    emulate_screen(1024, 768)
    expect(card_place).to match([ 24, be_between(56, 64), 240 ])

    # The Menu button has the focus and is not shown any more, so the key goes to the page.
    page.driver.browser.action.send_keys(:escape).perform
    expect(measured(1024)).to eq(whole(1024, lines: 1))
    expect(page).to have_no_css(".menu-button").and have_css(".main-menu a", count: 4).and have_css(".brand .icon")
  end

  # Its left and top edge and its width.
  def card_place = page.find(".main-menu").rect.then { |card| [ card.x, card.y, card.width ] }

  # The open card: its rows, its place under its button, and the rules of
  # accessibility.
  def expect_card
    expect(page).to have_css(".main-menu a", count: 4).and have_css(".main-menu a[aria-current=page]", text: "Izsaukumi")
    expect(card_rows).to eq([ [ 1, 48 ] ])
    expect([ *card_place, past_the_window ]).to match([ page.find(".menu-button").rect.x, be_between(56, 64), 240, 0 ])
    expect(page).to accessible
  end

  # How far a row stands from the left edge of the card, and its height.
  def card_rows
    left = card_place.first
    page.all(".main-menu a").map(&:rect).map { |row| [ row.x - left, row.height ] }.uniq
  end

  # Where the name of the system and the texts of the column start.
  def edges
    page.evaluate_script(<<~JS)
      (() => {
        const start = (part) => {
          const text = document.createRange()
          text.selectNodeContents(part)
          return Math.round(text.getBoundingClientRect().left)
        }
        return { brand: Math.round(document.querySelector(".brand").getBoundingClientRect().left),
                 texts: [ ...document.querySelectorAll(".column-head h2, .call-lead h3, .call-row .call-row-title, h2.column-part") ].map(start) }
      })()
    JS
  end

  # For each menu of the header: how far its right edge and that of its button
  # stand from the right edge of the window.
  def menus
    page.evaluate_script(<<~JS)
      [ "account", "theme", "language" ].map((name) => {
        const menu = document.getElementById(`${name}-menu`), button = document.querySelector(`[popovertarget=${name}-menu]`)
        button.click()
        const edges = [ menu, button ].map((part) => Math.round(innerWidth - part.getBoundingClientRect().right))
        menu.hidePopover()
        return edges
      })
    JS
  end

  # As in a browser that has no anchor positioning: a menu stands at the right
  # edge of the header's content instead.
  def without_anchors
    page.execute_script(<<~JS)
      for (const sheet of document.styleSheets) {
        for (let index = sheet.cssRules.length - 1; index >= 0; index -= 1) {
          if (sheet.cssRules[index].conditionText?.includes("anchor")) sheet.deleteRule(index)
        }
      }
    JS
  end

  def dispatcher_of_three_calls
    calls = %i[ critical high normal ].map { |priority| create(:alarm_call, priority:) }
    user(:dispatcher, locale: "lv").tap { |dispatcher| CallStep.new(calls.last, dispatcher).dispatch(create(:patrol_car)) }
  end

  # The header of the main screen spans the window, at the edge of the other
  # pages; the column's text starts there too (#193).
  it "keeps the name of the system beside its buttons on a phone, starts at the edge of the column's text in every wide window of " \
     "the main screen, with the menus by their buttons, and stands in the middle on another page", :aggregate_failures do
    sign_in_as(dispatcher_of_three_calls)
    emulate_screen(320, 800)
    open_page(root_path)
    expect(page).to have_css(".brand", text: "Patrol Call System").and have_no_css(".brand .icon")
    expect(measured(320)).to eq(whole(320))
    page.execute_script("document.getElementById('dress').remove()")

    at = ->(&measure) { [ 1280, 1512, 1920 ].map { |width| emulate_screen(width, 900) && measure.call } }
    expect(at.call { edges }).to all(eq("brand" => 24, "texts" => [ 24, 24, 24, 24, 24 ]))
    expect(at.call { menus }.flatten(1)).to all(satisfy { |menu, button| menu == button })
    without_anchors
    expect(at.call { menus.map(&:first) }).to all(eq([ 24, 24, 24 ]))

    visit calls_path
    expect(edges["brand"]).to eq(260)
  end
end
