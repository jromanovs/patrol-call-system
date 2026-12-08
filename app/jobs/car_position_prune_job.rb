# TRK-05, BR-20: once a night the car positions older than the period the
# administrator set are deleted, whatever the cars' sources are by then.
# PRT-08, BR-32: in the same run the sites of partners inactive for longer
# than they are kept, which the schedule of the jobs holds no job of its own for.
class CarPositionPruneJob < ApplicationJob
  def perform
    CarPosition.prune
    PartnerSite.prune
  end
end
