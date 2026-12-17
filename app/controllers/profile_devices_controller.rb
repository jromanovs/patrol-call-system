# #322: the sign-out of another device signed in to the account, from the
# profile, as on the devices page of a Google account. The crew has it too.
class ProfileDevicesController < ApplicationController
  skip_before_action :keep_crew_on_its_screen

  # The sign-in on this device ends by the sign-out of the account menu, and
  # one of another user is none of the user's devices: both are told as gone,
  # as is one that has ended meanwhile.
  def destroy
    device = Current.user.sessions.excluding(Current.session).find_by(id: params[:id])
    device&.destroy
    redirect_to profile_path, status: :see_other,
                              notice: device ? t(".signed_out", device: helpers.device_name(device)) : t(".gone")
  end
end
