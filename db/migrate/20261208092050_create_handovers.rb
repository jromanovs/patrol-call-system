# HND-01 ... HND-14: the handovers of calls between partners. A call taken
# from a partner (origin 2) has no site of ours: it names a site of the
# partner's list or carries a copy of the site, and its place is in its
# latitude and longitude, as for a crew's SOS. No row that exists changes:
# every call that exists has a site of ours or is a crew's SOS.
class CreateHandovers < ActiveRecord::Migration[8.1]
  def up
    create_handovers
    change_table :calls, bulk: true do |t|
      t.references :partner_site, foreign_key: true
      t.jsonb :site_copy
    end
    remove_check_constraint :calls, name: "calls_site"
    add_check_constraint :calls, "type = 'SosCall' OR origin = 2 AND guarded_site_id IS NULL AND " \
                                 "(partner_site_id IS NOT NULL OR site_copy IS NOT NULL) OR " \
                                 "guarded_site_id IS NOT NULL AND (registered_by_id IS NOT NULL OR origin <> 0)",
                         name: "calls_site"
  end

  def down
    remove_check_constraint :calls, name: "calls_site"
    add_check_constraint :calls, "type = 'SosCall' OR guarded_site_id IS NOT NULL AND (registered_by_id IS NOT NULL OR origin <> 0)",
                         name: "calls_site"
    change_table :calls, bulk: true do |t|
      t.remove_references :partner_site, foreign_key: true
      t.remove :site_copy
    end
    drop_table :handovers
  end

  private

  def create_handovers
    create_table :handovers do |t|
      t.string :number, null: false
      t.references :call, null: false, foreign_key: true
      t.references :partner, null: false, foreign_key: true
      t.integer :direction, null: false
      t.integer :status, null: false, default: 0
      t.references :parent, foreign_key: { to_table: :handovers, on_delete: :nullify }
      t.datetime :offered_at, null: false
      t.datetime :accepted_at, :dispatched_at, :crew_accepted_at, :arrived_at, :completed_at, :ended_at
      t.text :reason
      t.timestamps
    end
    # The same number stands for the handover in both installations.
    add_index :handovers, %i[ number direction ], unique: true
  end
end
