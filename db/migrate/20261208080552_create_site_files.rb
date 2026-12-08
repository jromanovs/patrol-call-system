# FIL-01: the pictures of a site, their files kept by Active Storage as the
# photos of calls are. Nothing that exists changes.
class CreateSiteFiles < ActiveRecord::Migration[8.1]
  def change
    create_table :site_files do |t|
      t.references :guarded_site, null: false, foreign_key: true
      t.string :caption, limit: 100
      t.timestamps
    end
  end
end
