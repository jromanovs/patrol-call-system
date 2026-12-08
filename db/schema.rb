# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_08_101519) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "unaccent"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.bigint "record_id", null: false
    t.string "record_type", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.string "content_type"
    t.datetime "created_at", null: false
    t.string "filename", null: false
    t.string "key", null: false
    t.text "metadata"
    t.string "service_name", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "addresses", force: :cascade do |t|
    t.integer "code", null: false
    t.datetime "created_at", null: false
    t.string "full_address", null: false
    t.decimal "latitude", precision: 8, scale: 6, null: false
    t.decimal "longitude", precision: 8, scale: 6, null: false
    t.string "postal_code"
    t.date "register_updated_on", null: false
    t.integer "status", default: 0, null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_addresses_on_code", unique: true
  end

  create_table "backups", force: :cascade do |t|
    t.datetime "accepted_at"
    t.datetime "arrived_at"
    t.bigint "call_id", null: false
    t.datetime "created_at", null: false
    t.bigint "patrol_car_id", null: false
    t.datetime "released_at"
    t.datetime "sent_at", null: false
    t.bigint "sent_by_id", null: false
    t.datetime "updated_at", null: false
    t.index ["call_id"], name: "index_backups_on_call_id"
    t.index ["patrol_car_id"], name: "index_backups_on_active_patrol_car", unique: true, where: "(released_at IS NULL)"
    t.index ["patrol_car_id"], name: "index_backups_on_patrol_car_id"
    t.index ["sent_by_id"], name: "index_backups_on_sent_by_id"
  end

  create_table "call_photos", force: :cascade do |t|
    t.bigint "call_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id"
    t.bigint "handover_id"
    t.index ["call_id"], name: "index_call_photos_on_call_id"
    t.index ["handover_id"], name: "index_call_photos_on_handover_id"
    t.index ["user_id"], name: "index_call_photos_on_user_id"
    t.check_constraint "(user_id IS NULL) <> (handover_id IS NULL)", name: "call_photos_one_source"
  end

  create_table "calls", force: :cascade do |t|
    t.datetime "accepted_at"
    t.integer "accuracy"
    t.datetime "acknowledged_at"
    t.bigint "acknowledged_by_id"
    t.integer "alarm_type"
    t.datetime "arrived_at"
    t.string "caller_name"
    t.string "caller_phone"
    t.text "cancellation_reason"
    t.datetime "closed_at"
    t.text "closing_note"
    t.datetime "created_at", null: false
    t.text "description"
    t.datetime "dispatched_at"
    t.bigint "dispatched_by_id"
    t.bigint "guarded_site_id"
    t.decimal "latitude", precision: 9, scale: 6
    t.decimal "longitude", precision: 9, scale: 6
    t.integer "outcome"
    t.bigint "patrol_car_id"
    t.datetime "placed_at"
    t.integer "priority", null: false
    t.bigint "raised_by_id"
    t.datetime "received_at", null: false
    t.bigint "registered_by_id"
    t.integer "sensor_zone"
    t.datetime "signalled_at"
    t.integer "signals"
    t.integer "status", default: 0, null: false
    t.string "type", null: false
    t.datetime "updated_at", null: false
    t.integer "reported_outcome"
    t.text "reported_note"
    t.datetime "reported_at"
    t.bigint "reported_by_id"
    t.bigint "closed_by_id"
    t.integer "origin", default: 0, null: false
    t.bigint "external_system_id"
    t.string "external_id", limit: 100
    t.bigint "partner_site_id"
    t.jsonb "site_copy"
    t.index ["acknowledged_by_id"], name: "index_calls_on_acknowledged_by_id"
    t.index ["closed_by_id"], name: "index_calls_on_closed_by_id"
    t.index ["dispatched_by_id"], name: "index_calls_on_dispatched_by_id"
    t.index ["external_system_id", "external_id"], name: "index_calls_on_external_system_id_and_external_id", unique: true
    t.index ["guarded_site_id"], name: "index_calls_on_guarded_site_id"
    t.index ["partner_site_id"], name: "index_calls_on_partner_site_id"
    t.index ["patrol_car_id"], name: "index_calls_on_active_patrol_car", unique: true, where: "((status = ANY (ARRAY[1, 2, 5])) AND (reported_at IS NULL))"
    t.index ["patrol_car_id"], name: "index_calls_on_patrol_car_id"
    t.index ["raised_by_id"], name: "index_calls_on_active_raised_by", unique: true, where: "(status = ANY (ARRAY[0, 1, 2, 5]))"
    t.index ["registered_by_id"], name: "index_calls_on_registered_by_id"
    t.index ["reported_by_id"], name: "index_calls_on_reported_by_id"
    t.index ["status"], name: "index_calls_on_status"
    t.check_constraint "(type::text = 'SosCall'::text) = (origin = 3)", name: "calls_origin"
    t.check_constraint "origin = 1 AND external_system_id IS NOT NULL AND external_id IS NOT NULL OR origin <> 1 AND external_system_id IS NULL AND external_id IS NULL", name: "calls_external"
    t.check_constraint "type::text <> 'SosCall'::text OR raised_by_id IS NOT NULL AND signals IS NOT NULL AND signalled_at IS NOT NULL AND (latitude IS NULL) = (longitude IS NULL)", name: "calls_sos_place"
    t.check_constraint "type::text = 'SosCall'::text OR origin = 2 AND guarded_site_id IS NULL AND (partner_site_id IS NOT NULL OR site_copy IS NOT NULL) OR guarded_site_id IS NOT NULL AND (registered_by_id IS NOT NULL OR origin <> 0)", name: "calls_site"
  end

  create_table "car_positions", force: :cascade do |t|
    t.integer "accuracy"
    t.datetime "created_at", null: false
    t.decimal "latitude", precision: 9, scale: 6, null: false
    t.decimal "longitude", precision: 9, scale: 6, null: false
    t.bigint "patrol_car_id", null: false
    t.datetime "recorded_at", null: false
    t.integer "source", null: false
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_car_positions_on_created_at"
    t.index ["patrol_car_id", "recorded_at"], name: "index_car_positions_on_patrol_car_id_and_recorded_at"
  end

  create_table "exchange_records", force: :cascade do |t|
    t.bigint "external_system_id"
    t.integer "direction", null: false
    t.string "kind", null: false
    t.integer "status"
    t.string "reference"
    t.datetime "at", null: false
    t.bigint "partner_id"
    t.string "message_id"
    t.index ["at"], name: "index_exchange_records_on_at"
    t.index ["external_system_id", "at"], name: "index_exchange_records_on_external_system_id_and_at"
    t.index ["partner_id", "message_id"], name: "index_exchange_records_on_partner_id_and_message_id", unique: true, where: "(message_id IS NOT NULL)"
    t.index ["partner_id"], name: "index_exchange_records_on_partner_id"
    t.check_constraint "(external_system_id IS NULL) <> (partner_id IS NULL)", name: "exchange_records_one_party"
  end

  create_table "external_systems", force: :cascade do |t|
    t.string "name", limit: 100, null: false
    t.string "api_key_digest"
    t.datetime "api_key_issued_at"
    t.boolean "active", default: true, null: false
    t.datetime "last_used_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "events_url", limit: 500
    t.string "secret_seed"
    t.index "lower((name)::text)", name: "index_external_systems_on_lower_name", unique: true
    t.index ["api_key_digest"], name: "index_external_systems_on_api_key_digest", unique: true
  end

  create_table "guarded_sites", force: :cascade do |t|
    t.text "access_notes"
    t.bigint "address_id", null: false
    t.string "client_name", null: false
    t.string "contract_number", null: false
    t.date "contract_start_date", null: false
    t.integer "contract_status", default: 0, null: false
    t.datetime "created_at", null: false
    t.integer "district", null: false
    t.string "keyholder_phone", null: false
    t.string "name", null: false
    t.integer "site_type", null: false
    t.datetime "updated_at", null: false
    t.string "number", limit: 20, null: false
    t.string "site_ref", limit: 20
    t.index "lower((contract_number)::text)", name: "index_guarded_sites_on_lower_contract_number", unique: true
    t.index "lower((number)::text)", name: "index_guarded_sites_on_lower_number", unique: true
    t.index "lower((site_ref)::text)", name: "index_guarded_sites_on_lower_site_ref", unique: true
    t.index ["address_id"], name: "index_guarded_sites_on_address_id"
  end

  create_table "handovers", force: :cascade do |t|
    t.string "number", null: false
    t.bigint "call_id", null: false
    t.bigint "partner_id", null: false
    t.integer "direction", null: false
    t.integer "status", default: 0, null: false
    t.bigint "parent_id"
    t.datetime "offered_at", null: false
    t.datetime "accepted_at"
    t.datetime "dispatched_at"
    t.datetime "crew_accepted_at"
    t.datetime "arrived_at"
    t.datetime "completed_at"
    t.datetime "ended_at"
    t.text "reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "sent_by_id"
    t.string "call_sign"
    t.string "crew_names"
    t.string "forwarded_to"
    t.integer "contractor_outcome"
    t.integer "result"
    t.integer "partner_result"
    t.text "contractor_note"
    t.jsonb "arrival_position"
    t.jsonb "closing_position"
    t.jsonb "track"
    t.index ["call_id"], name: "index_handovers_on_call_id"
    t.index ["number", "direction"], name: "index_handovers_on_number_and_direction", unique: true
    t.index ["parent_id"], name: "index_handovers_on_parent_id"
    t.index ["partner_id"], name: "index_handovers_on_partner_id"
    t.index ["sent_by_id"], name: "index_handovers_on_sent_by_id"
  end

  create_table "outbound_events", force: :cascade do |t|
    t.bigint "external_system_id"
    t.string "kind", null: false
    t.jsonb "body", null: false
    t.integer "attempts", default: 0, null: false
    t.datetime "next_attempt_at"
    t.datetime "delivered_at"
    t.datetime "failed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "partner_id"
    t.index ["external_system_id", "id"], name: "index_outbound_events_on_external_system_id_and_id"
    t.index ["partner_id"], name: "index_outbound_events_on_partner_id"
    t.check_constraint "(external_system_id IS NULL) <> (partner_id IS NULL)", name: "outbound_events_one_party"
  end

  create_table "partner_sites", force: :cascade do |t|
    t.bigint "partner_id", null: false
    t.string "site_ref", limit: 20, null: false
    t.string "address_text", null: false
    t.decimal "latitude", precision: 9, scale: 6, null: false
    t.decimal "longitude", precision: 9, scale: 6, null: false
    t.jsonb "details", default: {}, null: false
    t.boolean "active", default: true, null: false
    t.datetime "received_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["partner_id", "site_ref"], name: "index_partner_sites_on_partner_id_and_site_ref", unique: true
  end

  create_table "partners", force: :cascade do |t|
    t.string "name", limit: 100, null: false
    t.string "registration_number", limit: 11, null: false
    t.string "base_url", limit: 500, null: false
    t.string "inbound_key_digest"
    t.datetime "inbound_key_issued_at"
    t.string "inbound_secret_seed"
    t.string "previous_inbound_key_digest"
    t.string "previous_inbound_secret_seed"
    t.text "outbound_key_sealed"
    t.text "outbound_secret_sealed"
    t.datetime "outbound_entered_at"
    t.boolean "active", default: true, null: false
    t.datetime "inactive_since"
    t.datetime "last_message_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "cooperation", default: 1, null: false
    t.boolean "accepts_calls", default: false, null: false
    t.string "shared_fields", default: [], null: false, array: true
    t.string "returned_fields", default: [], null: false, array: true
    t.string "cities", default: [], null: false, array: true
    t.integer "accept_minutes"
    t.integer "arrival_minutes"
    t.integer "completion_minutes"
    t.boolean "requires_arrival_position", default: false, null: false
    t.boolean "requires_photo", default: false, null: false
    t.integer "sites_kept_months", default: 0, null: false
    t.jsonb "their_rules", default: {}, null: false
    t.index "lower((name)::text)", name: "index_partners_on_lower_name", unique: true
    t.index ["inbound_key_digest"], name: "index_partners_on_inbound_key_digest", unique: true
    t.index ["previous_inbound_key_digest"], name: "index_partners_on_previous_inbound_key_digest", unique: true
    t.index ["registration_number"], name: "index_partners_on_registration_number", unique: true
  end

  create_table "patrol_cars", force: :cascade do |t|
    t.string "call_sign", null: false
    t.datetime "created_at", null: false
    t.integer "crew_size", null: false
    t.integer "district", null: false
    t.string "model", null: false
    t.string "plate_number", null: false
    t.integer "position_source", default: 0, null: false
    t.integer "status", default: 0, null: false
    t.string "tracking_key_digest"
    t.string "tracking_key_hint"
    t.datetime "tracking_key_issued_at"
    t.datetime "updated_at", null: false
    t.index ["call_sign"], name: "index_patrol_cars_on_call_sign", unique: true
    t.index ["plate_number"], name: "index_patrol_cars_on_plate_number", unique: true
    t.index ["tracking_key_digest"], name: "index_patrol_cars_on_tracking_key_digest", unique: true
  end

  create_table "push_subscriptions", force: :cascade do |t|
    t.string "auth", null: false
    t.datetime "created_at", null: false
    t.text "endpoint", null: false
    t.string "locale"
    t.string "p256dh", null: false
    t.bigint "session_id", null: false
    t.datetime "updated_at", null: false
    t.index ["endpoint"], name: "index_push_subscriptions_on_endpoint", unique: true
    t.index ["session_id"], name: "index_push_subscriptions_on_session_id"
    t.check_constraint "locale::text = ANY (ARRAY['en'::character varying::text, 'lv'::character varying::text, 'ru'::character varying::text])", name: "push_subscriptions_locale"
  end

  create_table "sessions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "ip_address"
    t.datetime "updated_at", null: false
    t.string "user_agent"
    t.bigint "user_id", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "settings", force: :cascade do |t|
    t.integer "call_months", default: 24, null: false
    t.datetime "created_at", null: false
    t.integer "position_months", default: 24, null: false
    t.datetime "updated_at", null: false
    t.integer "warn_minutes", default: 1, null: false
    t.integer "overdue_minutes", default: 3, null: false
    t.integer "closer", default: 0, null: false
    t.string "site_number_mask", limit: 20, default: "99999999", null: false
    t.string "site_number_hint", limit: 100
    t.boolean "auto_dispatch", default: false, null: false
    t.index "(true)", name: "settings_one_row", unique: true
    t.check_constraint "call_months >= 3 AND call_months <= 1200", name: "settings_call_months"
    t.check_constraint "position_months >= 3 AND position_months <= 1200", name: "settings_position_months"
    t.check_constraint "site_number_mask::text ~ '^[9A./ -]{1,20}$'::text", name: "settings_site_number_mask"
    t.check_constraint "warn_minutes >= 1 AND overdue_minutes > warn_minutes AND overdue_minutes <= 240", name: "settings_wait_minutes"
  end

  create_table "site_files", force: :cascade do |t|
    t.bigint "guarded_site_id"
    t.string "caption", limit: 100
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "partner_site_id"
    t.index ["guarded_site_id"], name: "index_site_files_on_guarded_site_id"
    t.index ["partner_site_id"], name: "index_site_files_on_partner_site_id"
    t.check_constraint "(guarded_site_id IS NULL) <> (partner_site_id IS NULL)", name: "site_files_one_site"
  end

  create_table "site_shares", force: :cascade do |t|
    t.bigint "guarded_site_id", null: false
    t.bigint "partner_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["guarded_site_id"], name: "index_site_shares_on_guarded_site_id"
    t.index ["partner_id", "guarded_site_id"], name: "index_site_shares_on_partner_id_and_guarded_site_id", unique: true
  end

  create_table "solid_errors", force: :cascade do |t|
    t.text "exception_class", null: false
    t.text "message", null: false
    t.text "severity", null: false
    t.text "source"
    t.datetime "resolved_at"
    t.string "fingerprint", limit: 64, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["fingerprint"], name: "index_solid_errors_on_fingerprint", unique: true
    t.index ["resolved_at"], name: "index_solid_errors_on_resolved_at"
  end

  create_table "solid_errors_occurrences", force: :cascade do |t|
    t.bigint "error_id", null: false
    t.text "backtrace"
    t.json "context"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["error_id"], name: "index_solid_errors_occurrences_on_error_id"
  end

  create_table "step_positions", force: :cascade do |t|
    t.integer "accuracy"
    t.bigint "backup_id"
    t.bigint "call_id", null: false
    t.datetime "created_at", null: false
    t.integer "distance"
    t.decimal "latitude", precision: 9, scale: 6
    t.decimal "longitude", precision: 9, scale: 6
    t.integer "step", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["backup_id"], name: "index_step_positions_on_backup_id"
    t.index ["call_id"], name: "index_step_positions_on_call_id"
    t.index ["user_id"], name: "index_step_positions_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.string "api_key_digest"
    t.datetime "api_key_issued_at"
    t.datetime "created_at", null: false
    t.string "email_address", null: false
    t.string "google_uid"
    t.datetime "last_signed_in_at"
    t.string "locale"
    t.string "name", null: false
    t.string "password_digest", null: false
    t.bigint "patrol_car_id"
    t.integer "role", default: 0, null: false
    t.integer "theme", default: 0, null: false
    t.datetime "updated_at", null: false
    t.index ["api_key_digest"], name: "index_users_on_api_key_digest", unique: true
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
    t.index ["google_uid"], name: "index_users_on_google_uid", unique: true
    t.index ["patrol_car_id"], name: "index_users_on_patrol_car_id"
    t.check_constraint "(role = 3) = (patrol_car_id IS NOT NULL)", name: "users_car_only_for_crew"
    t.check_constraint "locale::text = ANY (ARRAY['en'::character varying::text, 'lv'::character varying::text, 'ru'::character varying::text])", name: "users_locale"
    t.check_constraint "theme = ANY (ARRAY[0, 1, 2])", name: "users_theme"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "backups", "calls"
  add_foreign_key "backups", "patrol_cars"
  add_foreign_key "backups", "users", column: "sent_by_id"
  add_foreign_key "call_photos", "calls"
  add_foreign_key "call_photos", "handovers"
  add_foreign_key "call_photos", "users"
  add_foreign_key "calls", "external_systems"
  add_foreign_key "calls", "guarded_sites"
  add_foreign_key "calls", "partner_sites"
  add_foreign_key "calls", "patrol_cars"
  add_foreign_key "calls", "patrol_cars", column: "raised_by_id"
  add_foreign_key "calls", "users", column: "acknowledged_by_id"
  add_foreign_key "calls", "users", column: "closed_by_id"
  add_foreign_key "calls", "users", column: "dispatched_by_id"
  add_foreign_key "calls", "users", column: "registered_by_id"
  add_foreign_key "calls", "users", column: "reported_by_id"
  add_foreign_key "car_positions", "patrol_cars"
  add_foreign_key "exchange_records", "external_systems"
  add_foreign_key "exchange_records", "partners"
  add_foreign_key "guarded_sites", "addresses"
  add_foreign_key "handovers", "calls"
  add_foreign_key "handovers", "handovers", column: "parent_id", on_delete: :nullify
  add_foreign_key "handovers", "partners"
  add_foreign_key "handovers", "users", column: "sent_by_id"
  add_foreign_key "outbound_events", "external_systems"
  add_foreign_key "outbound_events", "partners"
  add_foreign_key "partner_sites", "partners"
  add_foreign_key "push_subscriptions", "sessions"
  add_foreign_key "sessions", "users"
  add_foreign_key "site_files", "guarded_sites"
  add_foreign_key "site_files", "partner_sites"
  add_foreign_key "site_shares", "guarded_sites"
  add_foreign_key "site_shares", "partners"
  add_foreign_key "solid_errors_occurrences", "solid_errors", column: "error_id"
  add_foreign_key "step_positions", "backups"
  add_foreign_key "step_positions", "calls"
  add_foreign_key "step_positions", "users"
  add_foreign_key "users", "patrol_cars"
end
