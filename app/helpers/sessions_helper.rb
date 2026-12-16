# #317: a search engine asks for no language, so the sign-in page has an
# address of each language, and the address that follows the browser is the
# default of them (AUTH-08).
module SessionsHelper
  def sign_in_addresses
    Language.offered.to_h { |language| [ language, language_session_url(locale: language) ] }
            .merge("x-default" => new_session_url)
  end

  # The address of the page drawn: that of its language, or the default.
  def sign_in_address
    language = request.path_parameters[:locale].presence_in(Language.offered)
    language ? language_session_url(locale: language) : new_session_url
  end
end
