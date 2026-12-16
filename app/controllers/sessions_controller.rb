class SessionsController < ApplicationController
  include CaptchaVerification

  allow_unauthenticated_access only: %i[ new create ]
  skip_before_action :keep_crew_on_its_screen
  # BR-16: counted per address in ATTEMPTS, the cache all server processes share.
  rate_limit to: 10, within: 3.minutes, store: ATTEMPTS, only: :create,
             with: -> { redirect_to new_session_path, alert: t("common.try_later") }

  # #317: an address of a language the system does not offer is no page.
  def new
    language = request.path_parameters[:locale]
    raise ActionController::RoutingError, request.path if language && Language.offered.exclude?(language)
  end

  def create
    return redirect_to new_session_path, alert: t(".unverified") unless verify_altcha

    user = User.authenticate_by(params.permit(:email_address, :password))
    if user&.active?
      user.update!(last_signed_in_at: Time.current)
      start_new_session_for user
      redirect_to after_authentication_url
    else
      redirect_to new_session_path, alert: t(".refused")
    end
  end

  def destroy
    terminate_session
    redirect_to new_session_path, status: :see_other
  end

  private

  # #317: the address of a language draws the page in it, whatever the
  # browser asks for and the user chose.
  def page_language = request.path_parameters[:locale].presence_in(Language.offered) || super
end
