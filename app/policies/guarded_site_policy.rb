# The staff maintains sites: the dispatcher does, and the
# supervisor and the administrator can do all the dispatcher can (BR-14).
class GuardedSitePolicy < ApplicationPolicy
  %i[ index? show? create? update? destroy? ].each do |action|
    define_method(action) { staff? }
  end

  # FIL-01: the pictures of a site, to the staff and to the crew of a car
  # that has an active call for the site, its own or as a further car; the
  # site is ours, or one a partner gave (#285).
  def see_pictures?
    return staff? unless user&.crew?

    calls = Call.where(status: Call::ACTIVE, record.class.name.foreign_key => record.id)
    calls.where(patrol_car_id: user.patrol_car_id)
         .or(calls.where(id: Backup.active.where(patrol_car_id: user.patrol_car_id).select(:call_id))).exists?
  end
end
