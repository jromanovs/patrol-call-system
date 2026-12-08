# TRK-05, DEL-09, #199: what the administrator sets for the whole system — for
# how long car positions and calls are kept, and when a call waits too long.
class SettingsController < ApplicationController
  # Who may not set the settings does not open their page either.
  before_action -> { authorize :setting, :update? }
  before_action :load_page
  helper_method :in_force

  def show; end

  # TRK-05: a shorter period deletes what a longer one kept, so it is saved
  # only after the question about it is answered.
  def keep_positions
    @setting.position_months = params[:position_months]
    return refuse unless @setting.valid?
    return ask_about_shorter if @setting.shorter?(params[:position_months]) && params[:shorter] != "yes"

    @setting.save!
    redirect_to settings_path, notice: t(".kept", count: @setting.position_months), status: :see_other
  end

  # DEL-09: a shorter period deletes nothing by itself, so it asks nothing
  # (BR-23).
  def keep_calls
    @setting.call_months = params[:call_months]
    return refuse unless @setting.valid?

    @setting.save!
    redirect_to settings_path, notice: t(".kept", count: @setting.call_months), status: :see_other
  end

  # #199: the minutes of a long wait delete nothing, so they ask nothing.
  def keep_waits
    @setting.assign_attributes(warn_minutes: params[:warn_minutes], overdue_minutes: params[:overdue_minutes])
    return refuse unless @setting.valid?

    @setting.save!
    redirect_to settings_path, notice: t(".kept", warn: @setting.warn_minutes, overdue: @setting.overdue_minutes),
                               status: :see_other
  end

  # #178: who closes a call changes no record, so it asks nothing.
  def keep_closer
    @setting.closer = params[:closer]
    return refuse unless @setting.valid?

    @setting.save!
    redirect_to settings_path, notice: t(".kept.#{@setting.closer}"), status: :see_other
  end

  # #167: the format holds for numbers given from now on; the numbers given
  # stay, so it asks nothing.
  def keep_site_numbers
    @setting.assign_attributes(site_number_mask: params[:site_number_mask].to_s.strip,
                               site_number_hint: params[:site_number_hint].to_s.strip.presence)
    return refuse unless @setting.valid?

    @setting.save!
    redirect_to settings_path, notice: t(".kept", count: @setting.site_number_mask.length, mask: @setting.site_number_mask),
                               status: :see_other
  end

  # EXT-06: told on the page of external systems, where the setting stands.
  def keep_auto_dispatch
    @setting.update!(auto_dispatch: params[:auto_dispatch] == "1")
    redirect_to external_systems_path, notice: t(".kept.#{@setting.auto_dispatch? ? 'on' : 'off'}"), status: :see_other
  end

  private

  def load_page
    @setting = Setting.current
    @oldest = CarPosition.kept_since
  end

  # What the page says is kept comes from the saved settings, also while
  # @setting holds a period that was refused.
  def in_force = @setting.changed? ? Setting.current : @setting

  # The page again, with the refusal beside the field it is about.
  def refuse = render(:show, status: :unprocessable_content)

  # On the open page the question goes into the dialog frame. Asked for as a
  # page, it is the dialog alone, as the other dialogs are.
  def ask_about_shorter
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.replace("modal", template: "settings/shorter") }
      format.html { render :shorter, status: :unprocessable_content }
    end
  end
end
