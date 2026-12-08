# EVT-01 ... EVT-06: what an external system is told of its calls, and the
# record of the exchange with it. A system gets the address of its events and
# the random number its signing secret is worked out from; a system issued its
# key before has none until a new key. Nothing that exists changes.
class AddEvents < ActiveRecord::Migration[8.1]
  def change
    change_table :external_systems, bulk: true do |t|
      t.string :events_url, limit: 500
      t.string :secret_seed
    end
    create_outbound_events
    create_exchange_records
  end

  private

  def create_outbound_events
    create_table :outbound_events do |t|
      t.references :external_system, null: false, foreign_key: true, index: false
      t.string :kind, null: false
      t.jsonb :body, null: false
      t.integer :attempts, null: false, default: 0
      t.datetime :next_attempt_at
      t.datetime :delivered_at
      t.datetime :failed_at
      t.timestamps
    end
    # EVT-05: the events of a system after a number, in order.
    add_index :outbound_events, %i[ external_system_id id ]
  end

  def create_exchange_records
    create_table :exchange_records do |t|
      t.references :external_system, null: false, foreign_key: true, index: false
      t.integer :direction, null: false
      t.string :kind, null: false
      t.integer :status
      t.string :reference
      t.datetime :at, null: false
    end
    # EVT-06: the record newest first, of all systems or of one.
    add_index :exchange_records, :at
    add_index :exchange_records, %i[ external_system_id at ]
  end
end
