# #167: a site has a number of its own, up to 20 signs, unique regardless of
# letter case; its format is a mask of the settings, eight figures unless
# changed, with an optional hint in the administrator's words. The sites that
# exist get a number by the default format, in the order they were created.
class AddNumberToGuardedSites < ActiveRecord::Migration[8.1]
  NUMBERING = <<~SQL.squish.freeze
    UPDATE guarded_sites SET number = numbered.number
    FROM (SELECT id, lpad(row_number() OVER (ORDER BY created_at, id)::text, 8, '0') AS number FROM guarded_sites) numbered
    WHERE guarded_sites.id = numbered.id
  SQL

  def up
    add_column :guarded_sites, :number, :string, limit: 20
    execute NUMBERING
    change_column_null :guarded_sites, :number, false
    add_index :guarded_sites, "lower(number)", unique: true, name: "index_guarded_sites_on_lower_number"

    add_column :settings, :site_number_mask, :string, limit: 20, null: false, default: "99999999"
    add_column :settings, :site_number_hint, :string, limit: 100
    add_check_constraint :settings, "site_number_mask ~ '^[9A./ -]{1,20}$'", name: "settings_site_number_mask"
  end

  def down
    remove_check_constraint :settings, name: "settings_site_number_mask"
    remove_column :settings, :site_number_hint
    remove_column :settings, :site_number_mask
    remove_index :guarded_sites, name: "index_guarded_sites_on_lower_number"
    remove_column :guarded_sites, :number
  end
end
