# EVT-06: one request of the exchange with an external system, received with
# its key or sent to it, with the answer.
class ExchangeRecord < ApplicationRecord
  ANSWERS = %w[ failed ].freeze

  belongs_to :external_system

  enum :direction, { received: 0, sent: 1 }, validate: true
  validates :kind, :at, presence: true

  # Newest first; by system, by the days of a period in Riga time, and the
  # requests answered other than 2xx, or not at all.
  def self.list(system: nil, from: nil, to: nil, answer: nil)
    records = includes(:external_system).order(at: :desc, id: :desc)
    records = records.where(external_system_id: system) if system.present?
    records = records.where(at: from.in_time_zone..) if from
    records = records.where(at: ...(to + 1).in_time_zone) if to
    records = records.where("status IS NULL OR status NOT BETWEEN 200 AND 299") if answer == "failed"
    records
  end

  def failed? = status.nil? || !status.between?(200, 299)
end
