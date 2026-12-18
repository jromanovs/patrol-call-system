require "rails_helper"

# AUTH-08: the system is for its own users only, so no page of it goes to the
# results of a search engine. Google keeps a page out of them by noindex, and
# reads noindex only on a page robots.txt lets it read (Google Search Central,
# "Block Search indexing with noindex").
RSpec.describe "Search engines" do
  def kept_out = [ response.status, response.headers["X-Robots-Tag"] ]

  it "keeps the sign-in page out of the results" do
    get new_session_path

    expect(kept_out).to eq([ 200, "noindex" ])
  end

  it "keeps out the way to the sign-in page that a page behind it answers" do
    get calls_path

    expect(kept_out).to eq([ 302, "noindex" ])
  end

  it "keeps out the pages of a signed-in user" do
    sign_in_as(create(:user))
    get calls_path

    expect(kept_out).to eq([ 200, "noindex" ])
  end

  it "describes the system to no engine and no link preview" do
    get new_session_path

    tags = "meta[name=description], meta[property^='og:'], link[rel=canonical], link[rel=alternate][hreflang]"
    expect(response.parsed_body.css(tags)).to be_empty
  end

  it "lets the engines read every page, so that they read its noindex" do
    get "/robots.txt"

    expect([ response.status, response.body.lines.grep(/disallow/i) ]).to eq([ 200, [] ])
  end

  it "has no sitemap and no sign-in page at the address of a language" do
    statuses = %w[ /sitemap.xml /en/session/new /lv/session/new /ru/session/new ].map do |path|
      get path
      response.status
    end

    expect(statuses).to all(eq(404))
  end
end
