# #178: the crew reports the result of its call on site while the dispatcher
# closes it; a report may be changed until the closing.
class ReportsController < CallStepsController
  skip_before_action :keep_crew_on_its_screen

  def new; end

  def create
    step.report(params[:outcome], params[:note])
    redirect_to home_path, notice: t(".reported")
  end

  private

  def permission = :report?
end
