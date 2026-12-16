require "rails_helper"

# AUTH-08: the sign-in page is the one page a search engine may show, and it
# describes the system in its language. The pages behind the sign-in answer
# an anonymous request, a search engine's too, with the way to the sign-in
# page ("Sessions"), so no engine receives what they hold; robots.txt keeps
# the engines from asking for them.
RSpec.describe "Search engines" do
  # The tags a search engine and a link preview read from the head of a page.
  def described(page)
    tags = page.css("head meta[name=description], head meta[property^='og:']")
    tags.to_h { |tag| [ tag["name"] || tag["property"], tag["content"] ] }
        .merge(page.css("head link[rel=canonical]").to_h { |link| [ "canonical", link["href"] ] })
  end

  def alternates(page) = page.css("head link[rel=alternate][hreflang]").to_h { |link| [ link["hreflang"], link["href"] ] }

  # #317: an engine asks for no language, so each language has an address of
  # its own, and the page that follows the browser is the default.
  def addresses(host = "www.example.com")
    %w[ en lv ru ].to_h { |language| [ language, "http://#{host}/#{language}/session/new" ] }
                  .merge("x-default" => "http://#{host}/session/new")
  end

  # Each address of the sitemap with the alternates it names.
  def sitemap
    names = { "s" => "http://www.sitemaps.org/schemas/sitemap/0.9", "x" => "http://www.w3.org/1999/xhtml" }
    Nokogiri::XML(response.body).xpath("/s:urlset/s:url", names).to_h do |entry|
      [ entry.at_xpath("s:loc", names).text, entry.xpath("x:link[@rel='alternate']", names).to_h { |link| [ link["hreflang"], link["href"] ] } ]
    end
  end

  # The sign-in page in each language, the files it is drawn with and the
  # sitemap; no other page.
  def robots(host)
    <<~TEXT
      User-agent: *
      Allow: /$
      Allow: /session/new
      Allow: /en/session/new
      Allow: /lv/session/new
      Allow: /ru/session/new
      Allow: /assets/
      Allow: /sitemap.xml
      Disallow: /

      Sitemap: http://#{host}/sitemap.xml
    TEXT
  end

  { "lv" => "lv", "ru-RU,ru;q=0.9,en;q=0.8" => "ru", "en-GB" => "en", "" => "en" }.each do |asked, language|
    it "describes the sign-in page in #{language} to a browser that asks for #{asked.presence || 'no language'}", :aggregate_failures do
      get new_session_path, headers: { "Accept-Language" => asked }

      page = response.parsed_body
      description = I18n.t("sessions.new.description", locale: language)
      expect(described(page)).to match(
        "description" => description, "canonical" => "http://www.example.com/session/new",
        "og:type" => "website", "og:title" => page.at_css("title").text, "og:description" => description,
        "og:url" => "http://www.example.com/session/new", "og:image" => %r{\Ahttp://www\.example\.com/assets/icon-\w+\.png\z}
      )
      expect(alternates(page)).to eq(addresses)
    end
  end

  { "en" => "lv", "lv" => "ru", "ru" => "en" }.each do |language, asked|
    it "draws /#{language}/session/new in #{language} for a browser that asks for #{asked}, with a canonical link to itself" do
      get "/#{language}/session/new", headers: { "Accept-Language" => asked }

      page = response.parsed_body
      expect([ page.at_css("html")["lang"], described(page).values_at("description", "canonical", "og:url"), alternates(page) ])
        .to eq([ language, [ I18n.t("sessions.new.description", locale: language), addresses[language], addresses[language] ], addresses ])
    end
  end

  it "draws the language of the address for a user who chose another one" do
    sign_in_as(create(:user, locale: "ru"))
    get "/lv/session/new"

    expect(response.parsed_body.at_css("html")["lang"]).to eq("lv")
  end

  it "has no sign-in page for a language the system does not offer" do
    get "/de/session/new"

    expect(response).to have_http_status(:not_found)
  end

  # A page refused to an old browser (allow_browser) would be refused to an
  # engine as well, and would describe nothing.
  {
    "Googlebot" => "Mozilla/5.0 (Linux; Android 6.0.1; Nexus 5X Build/MMB29P) AppleWebKit/537.36 (KHTML, like Gecko) " \
                   "Chrome/141.0.7390.122 Mobile Safari/537.36 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)",
    "the link preview of Facebook" => "facebookexternalhit/1.1 (+http://www.facebook.com/externalhit_uatext.php)"
  }.each do |reader, agent|
    it "gives the description of the sign-in page to #{reader}", :aggregate_failures do
      get new_session_path, headers: { "User-Agent" => agent }

      expect(response).to have_http_status(:ok)
      expect(described(response.parsed_body)["description"]).to eq(I18n.t("sessions.new.description", locale: "en"))
    end
  end

  it "describes no page behind the sign-in" do
    sign_in_as(create(:user))
    get calls_path

    expect(described(response.parsed_body)).to be_empty
  end

  it "lets search engines read the sign-in page in each language, the files it is drawn with and the sitemap, and no other page" do
    get "/robots.txt"

    expect([ response.media_type, response.body ]).to eq([ "text/plain", robots("www.example.com") ])
  end

  it "lists the sign-in page of each language in the sitemap, each with all of them as alternates" do
    get "/sitemap.xml"

    expect([ response.media_type, sitemap ]).to eq([ "application/xml", addresses.values.index_with { addresses } ])
  end

  it "names the host it is asked by", :aggregate_failures do
    host! "patrol.example.org"

    get "/robots.txt"
    expect(response.body).to eq(robots("patrol.example.org"))
    get "/sitemap.xml"
    expect(sitemap.keys).to match_array(addresses("patrol.example.org").values)
    get "/lv/session/new"
    expect([ described(response.parsed_body)["canonical"], alternates(response.parsed_body) ])
      .to eq([ "http://patrol.example.org/lv/session/new", addresses("patrol.example.org") ])
  end

  # CRW-03 sends a crew on to its screen from every other page; the files for
  # the engines are no page of the staff.
  it "gives a signed-in crew the same files", :aggregate_failures do
    sign_in_as(create(:user, :crew))

    get "/robots.txt"
    expect([ response.status, response.body ]).to eq([ 200, robots("www.example.com") ])
    get "/sitemap.xml"
    expect([ response.status, sitemap.keys ]).to eq([ 200, addresses.values ])
  end
end
