# AUTH-08: what the search engines are told. The sign-in page is the one
# page open to everyone (BR-13), so it is the one they may read and list;
# the addresses are those of the host the request came to.
class SearchEnginesController < ApplicationController
  allow_unauthenticated_access
  skip_before_action :keep_crew_on_its_screen

  # The root only leads on to the sign-in page, which has an address of each
  # language (#317). The page is drawn with the files under the assets, which
  # an engine reads to see it as a browser does; the sitemap is read only
  # where it may be.
  def robots
    render plain: <<~TEXT
      User-agent: *
      Allow: /$
      Allow: #{new_session_path}
      #{Language.offered.map { |language| "Allow: #{language_session_path(locale: language)}" }.join("\n")}
      Allow: #{Rails.configuration.assets.prefix}/
      Allow: #{sitemap_path}
      Disallow: /

      Sitemap: #{sitemap_url}
    TEXT
  end

  def sitemap; end
end
