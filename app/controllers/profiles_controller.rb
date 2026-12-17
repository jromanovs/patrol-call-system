# USR-05: a signed-in user's own page. The crew has one too.
class ProfilesController < ApplicationController
  skip_before_action :keep_crew_on_its_screen

  # #322: the devices signed in to the account, this one first, the others
  # by their last use.
  def show
    @devices = [ Current.session, *Current.user.sessions.excluding(Current.session).order(updated_at: :desc, id: :desc) ]
  end
end
