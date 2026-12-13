require "rails_helper"

# #302: the pages draw their text in one font on every machine, Inter, served
# by the application itself, so that a line takes the same width on the
# machine of a developer, on the runner of the checks and on a phone.
RSpec.describe "The font of the pages" do
  include_context "without the seeded records"

  # The width of the words in the font of the body, once their letters are loaded.
  def width_of(words)
    page.evaluate_async_script(<<~JS, words)
      const [ words, done ] = arguments
      const font = `16px ${getComputedStyle(document.body).fontFamily}`
      document.fonts.load(font, words).then(() => {
        const pen = document.createElement("canvas").getContext("2d")
        pen.font = font
        done(pen.measureText(words).width)
      })
    JS
  end

  it "draws the text in Inter, loaded from the application", :aggregate_failures do
    visit new_session_path
    expect(page.evaluate_script("getComputedStyle(document.body).fontFamily")).to start_with('"Inter Variable"')
    # 224.99 px in Inter; 214.34 px in the font of macOS, wider still in that of Linux.
    expect(width_of("Trauksme: ielaušanās, Zona 3")).to be_within(1).of(225)
    expect(page.evaluate_script(<<~JS)).to eq([ "loaded" ])
      [ ...new Set([ ...document.fonts ].filter((face) => face.family.includes("Inter") && face.status !== "unloaded").map((face) => face.status)) ]
    JS
  end

  # The hint is all the field says of what it finds. Written into the field, it
  # fits when the field does not scroll. Inter, wider than the font of macOS,
  # cut the last letter of the Latvian one at 1280 px in a field of 24rem; the
  # Russian one at 1280 px and every one at 320 px are cut in either font (#304).
  %w[ en lv ].each do |locale|
    it "keeps the hint of the search of calls whole at 1280 px in #{locale}" do
      sign_in_as(create(:user, locale:))
      emulate_screen(1280, 800)
      visit calls_path
      expect(page).to have_css(".search-field input[type=search]")
      spare = page.evaluate_async_script(<<~JS)
        const done = arguments[arguments.length - 1], field = document.querySelector(".search-field input[type=search]")
        document.fonts.load(`16px ${getComputedStyle(field).fontFamily}`, field.placeholder).then(() => {
          field.value = field.placeholder
          done(field.clientWidth - field.scrollWidth) })
      JS
      expect(spare).to be >= 0
    end
  end
end
