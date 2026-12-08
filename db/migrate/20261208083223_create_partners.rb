# PRT-01 ... PRT-09: the partners, the sites on their lists and the sites
# they give. A picture belongs to a site of ours or of a partner, and a
# message or a record of the exchange to an external system or a partner.
# No row that exists changes: every picture, event and record now has a site
# of ours or an external system.
class CreatePartners < ActiveRecord::Migration[8.1]
  def change
    create_partners
    add_partner_rules
    create_table :site_shares do |t|
      t.references :guarded_site, null: false, foreign_key: true
      t.references :partner, null: false, foreign_key: true, index: false
      t.timestamps
    end
    add_index :site_shares, %i[ partner_id guarded_site_id ], unique: true
    create_partner_sites
    give_site_files_a_partner_site
    give_the_exchange_a_partner
  end

  private

  def create_partners
    create_table :partners do |t|
      t.string :name, limit: 100, null: false
      t.string :registration_number, limit: 11, null: false
      t.string :base_url, limit: 500, null: false
      t.string :inbound_key_digest, index: { unique: true }
      t.datetime :inbound_key_issued_at
      t.string :inbound_secret_seed
      t.string :previous_inbound_key_digest, index: { unique: true }
      t.string :previous_inbound_secret_seed
      t.text :outbound_key_sealed
      t.text :outbound_secret_sealed
      t.datetime :outbound_entered_at
      t.boolean :active, null: false, default: true
      t.datetime :inactive_since
      t.datetime :last_message_at
      t.timestamps
    end
    add_index :partners, "lower((name)::text)", unique: true, name: "index_partners_on_lower_name"
    add_index :partners, :registration_number, unique: true
  end

  # PRT-03, PRT-04, PRT-09: every rule off for a new partner.
  def add_partner_rules
    change_table :partners, bulk: true do |t|
      t.integer :cooperation, null: false, default: 1
      t.boolean :accepts_calls, null: false, default: false
      t.string :shared_fields, array: true, null: false, default: []
      t.string :returned_fields, array: true, null: false, default: []
      t.string :cities, array: true, null: false, default: []
      t.integer :accept_minutes
      t.integer :arrival_minutes
      t.integer :completion_minutes
      t.boolean :requires_arrival_position, null: false, default: false
      t.boolean :requires_photo, null: false, default: false
      t.integer :sites_kept_months, null: false, default: 0
      t.jsonb :their_rules, null: false, default: {}
    end
  end

  def create_partner_sites
    create_table :partner_sites do |t|
      t.references :partner, null: false, foreign_key: true, index: false
      t.string :site_ref, limit: 20, null: false
      t.string :address_text, null: false
      t.decimal :latitude, precision: 9, scale: 6, null: false
      t.decimal :longitude, precision: 9, scale: 6, null: false
      t.jsonb :details, null: false, default: {}
      t.boolean :active, null: false, default: true
      t.datetime :received_at, null: false
      t.timestamps
    end
    add_index :partner_sites, %i[ partner_id site_ref ], unique: true
  end

  def give_site_files_a_partner_site
    change_column_null :site_files, :guarded_site_id, true
    add_reference :site_files, :partner_site, foreign_key: true
    add_check_constraint :site_files, "(guarded_site_id IS NULL) <> (partner_site_id IS NULL)", name: "site_files_one_site"
  end

  # EVT-04: a message of a partner is taken once.
  def give_the_exchange_a_partner
    %i[ outbound_events exchange_records ].each do |table|
      change_column_null table, :external_system_id, true
      add_reference table, :partner, foreign_key: true
      add_check_constraint table, "(external_system_id IS NULL) <> (partner_id IS NULL)", name: "#{table}_one_party"
    end
    add_column :exchange_records, :message_id, :string
    add_index :exchange_records, %i[ partner_id message_id ], unique: true, where: "message_id IS NOT NULL"
  end
end
