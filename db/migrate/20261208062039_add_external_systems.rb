# EXT-01 ... EXT-06: the programs that register calls by a key of their own.
# A site gets the number the monitoring software knows it by; a call of the
# origin system (1) gets that system and the number of the alarm in it, and
# no other call has either; the setting that sends the nearest free car by
# itself is off. Nothing that exists changes: no call has the origin system
# yet, and the code before this change, while it is replaced, writes none of
# the new columns.
class AddExternalSystems < ActiveRecord::Migration[8.1]
  def change
    create_table :external_systems do |t|
      t.string :name, limit: 100, null: false
      t.string :api_key_digest
      t.datetime :api_key_issued_at
      t.boolean :active, null: false, default: true
      t.datetime :last_used_at
      t.timestamps
    end
    add_index :external_systems, "lower((name)::text)", unique: true, name: "index_external_systems_on_lower_name"
    add_index :external_systems, :api_key_digest, unique: true

    add_column :guarded_sites, :site_ref, :string, limit: 20
    add_index :guarded_sites, "lower((site_ref)::text)", unique: true, name: "index_guarded_sites_on_lower_site_ref"

    add_reference :calls, :external_system, foreign_key: true, index: false
    add_column :calls, :external_id, :string, limit: 100
    add_index :calls, %i[ external_system_id external_id ], unique: true
    add_check_constraint :calls, "origin = 1 AND external_system_id IS NOT NULL AND external_id IS NOT NULL OR " \
                                 "origin <> 1 AND external_system_id IS NULL AND external_id IS NULL",
                         name: "calls_external"

    add_column :settings, :auto_dispatch, :boolean, null: false, default: false
  end
end
