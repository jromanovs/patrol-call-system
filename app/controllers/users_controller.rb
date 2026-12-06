# User management for the administrator (USR-01 ... USR-03). #182: the list,
# with a user or the form of one in the panel beside it.
class UsersController < ApplicationController
  before_action :set_user, only: %i[ edit update destroy ]

  def index
    authorize User
    list
    @shown = User.find_by(id: params[:user])
    @asked = @shown&.deletable? && @shown != Current.user && params[:ask] == "delete"
  end

  def new
    @user = authorize User.new
    form
  end

  def create
    @user = authorize User.new(user_params)
    if @user.save
      redirect_to users_path(user: @user.id), notice: t(".created")
    else
      form(status: :unprocessable_content)
    end
  end

  def edit = form

  # An empty car is a choice (USR-02). #182: also the user made inactive from
  # the bar of the panel.
  def update
    # USR-08: a password is not a field of this form; it has a dialog of its own.
    if @user.update(user_params.except(:password))
      redirect_to users_path(user: @user.id), notice: t(".updated")
    else
      form(status: :unprocessable_content)
    end
  end

  def destroy
    if @user.destroy
      redirect_to users_path, notice: t(".deleted"), status: :see_other
    else
      redirect_to users_path(user: @user.id), alert: @user.kept_reason, status: :see_other
    end
  end

  private

  def list
    @users = User.includes(:patrol_car, :avatar_attachment).order(:name)
  end

  def form(status: :ok)
    list
    render :index, status:
  end

  def set_user
    @user = authorize User.find(params.expect(:id))
  end

  def user_params
    params.expect(user: %i[ email_address name role patrol_car_id password active ])
  end
end
