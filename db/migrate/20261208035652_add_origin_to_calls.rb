# BR-24: every call has an origin, a dispatcher (0), an external system (1),
# a partner (2) or a crew's SOS (3). The calls that exist were entered by a
# dispatcher, or raised by a crew. A dispatcher is the default, so that the
# code before this change still registers a call while it is replaced. A call
# from an external system or a partner has nobody who registered it; a
# dispatcher's call still has.
class AddOriginToCalls < ActiveRecord::Migration[8.1]
  def up
    add_column :calls, :origin, :integer, null: false, default: 0
    execute "UPDATE calls SET origin = 3 WHERE type = 'SosCall'"
    remove_check_constraint :calls, name: "calls_site"
    add_check_constraint :calls, "type = 'SosCall' OR guarded_site_id IS NOT NULL AND (registered_by_id IS NOT NULL OR origin <> 0)",
                         name: "calls_site"
    add_check_constraint :calls, "(type = 'SosCall') = (origin = 3)", name: "calls_origin"
  end

  def down
    remove_check_constraint :calls, name: "calls_origin"
    remove_check_constraint :calls, name: "calls_site"
    add_check_constraint :calls, "type = 'SosCall' OR guarded_site_id IS NOT NULL AND registered_by_id IS NOT NULL",
                         name: "calls_site"
    remove_column :calls, :origin
  end
end
