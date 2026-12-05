# #178: the result the crew reports while the dispatcher closes the call, who
# closed it, and who closes a call: the dispatcher unless the administrator
# lets the crew. A car that reported is free for a new call, so a reported
# call no longer holds the one active call a car may have.
class AddReportToCalls < ActiveRecord::Migration[8.1]
  def change
    change_table :calls, bulk: true do |calls|
      calls.integer :reported_outcome
      calls.text :reported_note
      calls.datetime :reported_at
      calls.references :reported_by, foreign_key: { to_table: :users }
      calls.references :closed_by, foreign_key: { to_table: :users }
    end
    add_column :settings, :closer, :integer, null: false, default: 0
    remove_index :calls, :patrol_car_id, name: "index_calls_on_active_patrol_car", unique: true,
                                         where: "(status = ANY (ARRAY[1, 2, 5]))"
    add_index :calls, :patrol_car_id, name: "index_calls_on_active_patrol_car", unique: true,
                                      where: "(status = ANY (ARRAY[1, 2, 5])) AND reported_at IS NULL"
  end
end
