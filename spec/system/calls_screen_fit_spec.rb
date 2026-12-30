require "rails_helper"

# #303, #304, #305: the screen of calls fits every width from a phone to a
# wide screen in each language. The page never scrolls sideways; where the
# table is still wider than the list it scrolls in a frame of its own, so
# that no column stays under the panel of a call; the views stay whole; and
# the search says above its field what it finds.
RSpec.describe "The screen of calls at every width" do
  include_context "without the seeded records"

  def site(number, street)
    address = create(:address, full_address: "#{street} #{number}, Rīga, LV-1011", latitude: 56.9561, longitude: 24.1235)
    create(:guarded_site, name: "Demo Veikals #{number}", address:)
  end

  # Three calls with the longest texts of a row: one waiting, one with a car
  # on its way, one closed with its outcome.
  def calls_of(dispatcher)
    create(:alarm_call, guarded_site: site(1, "Krišjāņa Valdemāra iela"), priority: :critical, alarm_type: :intrusion)
    sent = create(:alarm_call, guarded_site: site(2, "Brīvības gatve"), priority: :high, alarm_type: :fire)
    CallStep.new(sent, dispatcher).dispatch(create(:patrol_car, call_sign: "P-12"))
    done = create(:alarm_call, guarded_site: site(3, "Tērbatas iela"), priority: :high, alarm_type: :intrusion)
    crew = create(:user, :crew, patrol_car: create(:patrol_car, call_sign: "P-104"))
    CallStep.new(done, dispatcher).dispatch(crew.patrol_car)
    CallStep.new(done.reload, crew).arrive
    CallStep.new(done.reload, crew).report("false_alarm", "Durvis aizvērtas, bojājumu nav.")
    done
  end

  # The pixels cut at each width from 320 to 1440 px, in steps of 16: of the
  # page past the window, of the views past their box, and of the last column
  # under the panel beside the list once scrolled to.
  def cuts(widths)
    widths.filter_map do |width|
      emulate_screen(width, 900)
      cut = page.evaluate_script(<<~JS)
        (() => {
          const views = document.querySelector(".views"), panel = document.querySelector(".call-panel")
          const past = [ document.documentElement.scrollWidth - innerWidth, views.scrollWidth - views.clientWidth ]
          const beside = panel && getComputedStyle(panel).position !== "fixed"
          const last = beside && [ ...document.querySelectorAll(".calls-table thead th") ].filter((cell) => cell.offsetWidth > 0).at(-1)
          if (last) last.scrollIntoView({ block: "nearest", inline: "end" })
          const covered = last ? Math.round(last.getBoundingClientRect().right - panel.getBoundingClientRect().left) : 0
          document.querySelectorAll(".table-frame").forEach((frame) => { frame.scrollLeft = 0 })
          window.scrollTo(0, 0)
          return [ ...past, covered ]
        })()
      JS
      "#{width}: #{%w[ page views column ].zip(cut).select { |_, pixels| pixels.positive? }.join(' ')}" if cut.any?(&:positive?)
    end
  end

  # A hint inside a field disappears once typed into and was cut at 320 px in
  # every language; the label above the field stays and wraps (#304).
  let(:labels) do
    {
      "en" => "Search: number, site, caller or car",
      "lv" => "Meklēšana: numurs, objekts, zvanītājs vai automašīna",
      "ru" => "Поиск: номер, объект, звонивший или машина"
    }
  end

  def label_whole?(width)
    emulate_screen(width, 900)
    page.evaluate_script(<<~JS)
      (() => { const label = document.querySelector(".search-field label")
               return label.clientWidth > 1 && label.scrollWidth <= label.clientWidth
                 && label.scrollHeight <= label.clientHeight && label.getBoundingClientRect().right <= innerWidth })()
    JS
  end

  # Below 1024 px the panel lies over the list, which stays as it is alone.
  def expect_nothing_cut_in(locale, widths)
    expect(page).to have_css("html[lang=#{locale}] table.calls-table tr.call-line", count: 3)
    expect([ locale, *cuts(widths) ]).to eq([ locale ])
  end

  it "cuts nothing of the list, alone and beside the panel of a call, and says whole above the field of the search what it finds, " \
     "in every language", :aggregate_failures do
    dispatcher = create(:user)
    done = calls_of(dispatcher)
    sign_in_as(dispatcher)

    labels.each do |locale, words|
      dispatcher.update!(locale:)
      visit calls_path
      expect_nothing_cut_in(locale, (320..1440).step(16))
      expect(find(".search-field label", visible: :all).text(:all)).to eq(words)
      expect(find(".search-field input[type=search]")[:placeholder]).to be_blank
      expect([ 320, 1280 ].reject { |width| label_whole?(width) }).to be_empty, "the label in #{locale}"

      visit calls_path(call: done.id)
      expect(page).to have_css("#call-panel h2")
      expect_nothing_cut_in(locale, [ 320, *(1024..1440).step(16) ])
    end
  end
end
