# #199: after how many minutes the board marks a call that waits for a car,
# first as a warning, later as overdue; the database holds them to the rule
# the settings page asks for.
class AddWaitMinutesToSettings < ActiveRecord::Migration[8.1]
  def change
    add_column :settings, :warn_minutes, :integer, null: false, default: 1
    add_column :settings, :overdue_minutes, :integer, null: false, default: 3
    add_check_constraint :settings, "warn_minutes >= 1 AND overdue_minutes > warn_minutes AND overdue_minutes <= 240",
                         name: "settings_wait_minutes"
  end
end
