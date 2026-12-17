require "rails_helper"

# Every main screen passes the rules of WCAG 2.1 A and AA that axe-core
# checks, in the light and in the dark theme (USR-09, SPECIFICATION.md 4.3).
RSpec.describe "Accessibility of the main screens" do
  include_context "without the seeded records"

  let(:car) { create(:patrol_car, call_sign: "P-12") }
  let(:dispatcher) { create(:user) }
  let(:site) { create(:guarded_site, name: "Demo Shop 10") }
  let(:waiting) { create(:alarm_call, guarded_site: site, priority: :critical, alarm_type: :panic, sensor_zone: 2) }
  let(:sent) do
    office = create(:guarded_site, name: "Demo Office 4", site_type: :office,
                                   address: create(:address, full_address: "Raiņa bulvāris 19, Rīga, LV-1050"))
    create(:alarm_call, guarded_site: office, priority: :normal).tap do |call|
      CallStep.new(call, dispatcher).dispatch(car)
    end
  end

  def rules = %i[ wcag2a wcag2aa wcag21a wcag21aa ]

  before do
    allow(MapBuild).to receive(:new)
      .and_return(instance_double(MapBuild, current: "latvia-2026-10-02T142910Z.pmtiles", attempted_since?: true))
    waiting
    sent
    # #166: the call that waits is offered this car.
    create(:car_position, patrol_car: create(:patrol_car, call_sign: "P-03", position_source: :traccar))
  end

  %w[ light dark ].each do |theme|
    context "with the #{theme} theme" do
      it "keeps the sign-in page clean" do
        visit "/up"
        prefer_colour_scheme(theme)
        visit new_session_path

        expect(page.evaluate_script("matchMedia('(prefers-color-scheme: dark)').matches")).to eq(theme == "dark")
        expect(page).to be_axe_clean.according_to(*rules)
      end

      {
        "the board with its map (DSP-05)" => -> { root_path },
        "the list of calls" => -> { calls_path },
        # #244: the form of a new call lives in the column of the board.
        "the board with the form of a new call open" => -> { root_path(register: 1) },
        "the page of a call" => -> { call_path(sent) },
        "the list of sites" => -> { guarded_sites_path },
        "the page of a site" => -> { guarded_site_path(site) },
        "the list of cars" => -> { patrol_cars_path },
        "the page of a car" => -> { patrol_car_path(car) },
        "the addresses" => -> { addresses_path },
        "the summary of calls" => -> { calls_path(view: "summary") },
        "the users" => -> { users_path },
        "the tracking of cars" => -> { tracking_path },
        "the profile" => -> { profile_path },
        "the settings" => -> { settings_path }
      }.each do |screen, path|
        it "keeps #{screen} clean" do
          sign_in_as(create(:user, :administrator, theme:))
          visit instance_exec(&path)

          expect(page).to have_current_path(instance_exec(&path)).and have_css("body[data-theme='#{theme}']")
          expect(page).to be_axe_clean.according_to(*rules)
        end
      end

      # #322: the row of another device, with its Sign out, and the telling
      # after a sign-out.
      it "keeps the profile with the devices signed in to the account clean" do
        user = create(:user, :administrator, locale: "en", theme:)
        user.sessions.create!(user_agent: "Mozilla/5.0 (Linux; Android 14) Chrome/131.0.0.0 Mobile Safari/537.36", ip_address: "46.109.33.7")
        user.sessions.create!(ip_address: "212.3.192.40")
        sign_in_as(user)
        visit profile_path
        click_on "Sign out of Chrome on Android"

        expect(page).to have_css(".flash", text: "Signed out of Chrome on Android").and have_css("body[data-theme='#{theme}']")
        expect(page).to have_button("Sign out of Unknown browser on an unknown system")
        expect(page).to be_axe_clean.according_to(*rules)
      end

      it "keeps the crew screen clean" do
        sign_in_as(create(:user, :crew, patrol_car: car, theme:))
        visit crew_path

        expect(page).to have_current_path(crew_path).and have_css("body[data-theme='#{theme}']")
        expect(page).to be_axe_clean.according_to(*rules)
      end

      # #174: the form of a new call in the column of the board, a site chosen.
      it "keeps the form of a new call in the column of the board clean" do
        sign_in_as(create(:user, locale: "en", theme:))
        visit root_path
        click_link "Register call"
        page.find("#calls-column [role=combobox]").send_keys(site.contract_number)
        page.find("[role=option]", text: site.number).click

        expect(page).to have_css(".site-chosen").and have_css("body[data-theme='#{theme}']")
        expect(page).to be_axe_clean.according_to(*rules)
      end
    end
  end
end
