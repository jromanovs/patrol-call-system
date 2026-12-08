# HND-06, HND-10, HND-15: what the contractor's call-out brings back to the
# principal, each side's result, and a photo of a call that came as a copy
# with a handover in place of a crew user. No row that exists changes: every
# photo that exists has its crew user.
class AddCallOutsToHandovers < ActiveRecord::Migration[8.1]
  def change
    change_table :handovers, bulk: true do |t|
      t.references :sent_by, foreign_key: { to_table: :users }
      t.string :call_sign, :crew_names, :forwarded_to
      t.integer :contractor_outcome, :result, :partner_result
      t.text :contractor_note
      t.jsonb :arrival_position, :closing_position, :track
    end
    change_column_null :call_photos, :user_id, true
    add_reference :call_photos, :handover, foreign_key: true
    add_check_constraint :call_photos, "(user_id IS NULL) <> (handover_id IS NULL)", name: "call_photos_one_source"
  end
end
