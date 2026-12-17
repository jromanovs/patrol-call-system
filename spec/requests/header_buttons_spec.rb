require "rails_helper"

# 4.3: the three buttons that stand last in the header look alike: an icon or
# a picture, what is chosen, and a chevron; a row of their menus begins with
# an icon.
RSpec.describe "The buttons of the theme, the language and the account in the header" do
  let(:user) { create(:user, name: "Demo Dispatcher") }

  def page = response.parsed_body

  # The name of the icon a picture is drawn by.
  def drawn(picture) = IconsHelper::OUTLINES.key(picture.at_css("path")&.[]("d"))

  # What a button shows, in its order: an icon by its name, anything else by its class.
  def shown(button)
    seen = button.element_children.reject { |part| part["class"].to_s.include?("visually-hidden") }
    seen.map { |part| part.name == "svg" ? drawn(part) : part["class"].to_s.split.first }
  end

  # Each row of a menu: the icon it begins with, and its name.
  def rows(menu) = page.css("##{menu}-menu a, ##{menu}-menu button").map { |row| [ drawn(row.element_children.first), row.text.squish ] }

  before { sign_in_as(user) }

  it "shows on the theme button the icon of the present theme and a chevron", :aggregate_failures do
    { "system" => "computer-desktop", "light" => "sun", "dark" => "moon" }.each do |theme, icon|
      user.update!(theme:)
      get calls_path

      expect(shown(page.at_css("header button.theme-button"))).to eq([ icon, "chevron-down" ])
    end
  end

  it "shows on the language button a globe, the code of the language and a chevron" do
    get calls_path

    expect(shown(page.at_css("header button.language-button"))).to eq([ "globe-alt", "language-code", "chevron-down" ])
  end

  it "shows on the account button the picture and a chevron" do
    get calls_path

    expect(shown(page.at_css("header button.account-button"))).to eq([ "avatar", "chevron-down" ])
  end

  it "begins every row of the theme menu and of the language menu with an icon", :aggregate_failures do
    get calls_path

    expect(rows("theme")).to eq([ [ "computer-desktop", "System" ], [ "sun", "Light" ], [ "moon", "Dark" ] ])
    expect(rows("language")).to eq([ [ "language", "English" ], [ "language", "Latviešu" ], [ "language", "Русский" ] ])
  end

  it "begins every row of the account menu with an icon of the same set (EXT-01, PRT-01)", :aggregate_failures do
    get calls_path
    expect(rows("account")).to eq([ [ "user", "Profile" ], [ "key", "API key" ], [ "arrow-right-on-rectangle", "Sign out" ] ])

    sign_in_as(create(:user, :administrator))
    get calls_path
    expect(rows("account")).to eq([ [ "user", "Profile" ], [ "key", "API key" ], [ "trash", "Delete old calls" ], [ "users", "Users" ],
                                    [ "map-pin", "Tracking" ], [ "globe-alt", "External systems" ], [ "flag", "Partners" ],
                                    [ "cog-6-tooth", "Settings" ],
                                    [ "arrow-right-on-rectangle", "Sign out" ] ])
    expect(page.css("#account-menu svg").map { |icon| icon["aria-hidden"] }).to eq([ "true" ] * 9)

    sign_in_as(create(:user, :crew))
    get crew_path
    expect(rows("account")).to eq([ [ "user", "Profile" ], [ "arrow-right-on-rectangle", "Sign out" ] ])
  end

  # As an administrator: the account menu has all of its rows.
  it "draws an icon of a button at 20 px, a chevron and an icon of a row at 16 px", :aggregate_failures do
    sign_in_as(create(:user, :administrator))
    get calls_path
    sizes = ->(found) { page.css(found).map { |icon| [ icon["width"], icon["height"] ] }.uniq }

    expect(sizes.call("header button.theme-button svg:not(.chevron), header button.language-button svg.globe")).to eq([ %w[ 20 20 ] ])
    expect(sizes.call("header button.header-button svg.chevron, #theme-menu svg, #language-menu svg, #account-menu svg"))
      .to eq([ %w[ 16 16 ] ])
  end

  it "hides every icon from a screen reader and keeps the names of the three buttons", :aggregate_failures do
    get calls_path
    names = %w[ theme language account ].map { |button| page.at_css("header button.#{button}-button .visually-hidden").text.squish }

    expect(page.css("header .header-bar svg").map { |icon| icon["aria-hidden"] }.uniq).to eq(%w[ true ])
    expect(names).to eq([ "Theme: System", "Language: English", "Account, Demo Dispatcher" ])
  end

  it "has the same buttons on the crew's screen" do
    sign_in_as(create(:user, :crew))
    get crew_path

    expect(%w[ theme language account ].map { |button| shown(page.at_css("header button.#{button}-button")) })
      .to eq([ %w[ computer-desktop chevron-down ], %w[ globe-alt language-code chevron-down ], %w[ avatar chevron-down ] ])
  end

  # The icons are no drawing of the application's own.
  it "keeps the icons beside the name of their set and of its licence" do
    expect(Rails.root.join("app/helpers/icons_helper.rb").read).to include("Heroicons", "MIT licence", "Copyright (c) Tailwind Labs, Inc.")
    # #199: the clock of a call that waits too long is the seventeenth; #177: the
    # signs of the crew's three steps make twenty; #200: the held sound, one more;
    # #179: the search, Filters, the removal of a filter and Delete old calls;
    # #322: the phone in the list of the devices signed in to the account.
    expect(Rails.root.join("SPECIFICATION.md").read).to match(/\*\*Heroicons\*\*.*MIT.*Twenty-six of its outline icons/)
    expect(IconsHelper::OUTLINES.size).to eq(26)
  end
end
