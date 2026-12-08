# EXT-01: a program that works with the system by a key of its own, such as
# the alarm monitoring software. It is no user: it signs in nowhere.
class ExternalSystem < ApplicationRecord
  include ApiKeyed

  # EXT-01: the states the list is narrowed to.
  STATES = %w[ active inactive ].freeze

  has_many :calls, dependent: nil
  # BR-9: a system that registered calls stays; it is made inactive instead.
  before_destroy :without_calls

  normalizes :name, with: ->(name) { name.strip }
  validates :name, presence: true, length: { in: 2..100 }, uniqueness: { case_sensitive: false }

  # EXT-01: the systems by name, for a text of 2 characters or more and a state.
  def self.list(text: nil, state: nil)
    systems = order(:name)
    systems = systems.where(active: state == "active") if STATES.include?(state)
    systems = systems.where("name ILIKE ?", "%#{sanitize_sql_like(text.strip)}%") if text.to_s.strip.length >= 2
    systems
  end

  # EXT-01: how much the system registers now.
  def calls_in_week = calls.where(received_at: 7.days.ago..).count

  def kept_reason = I18n.t("models.external_system.kept_by_calls", count: calls.count)

  private

  def without_calls
    return unless calls.exists?

    errors.add(:base, kept_reason)
    throw :abort
  end
end
