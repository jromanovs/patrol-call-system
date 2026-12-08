# EXT-01: a program that works with the system by a key of its own, such as
# the alarm monitoring software. It is no user: it signs in nowhere.
class ExternalSystem < ApplicationRecord
  include ApiKeyed

  # EXT-01: the states the list is narrowed to.
  STATES = %w[ active inactive ].freeze

  has_many :calls, dependent: nil
  # EVT-01, EVT-06: what it is told and what it exchanged go with it.
  has_many :outbound_events, dependent: :delete_all
  has_many :exchange_records, dependent: :delete_all
  # BR-9: a system that registered calls stays; it is made inactive instead.
  before_destroy :without_calls

  normalizes :name, with: ->(name) { name.strip }
  validates :name, presence: true, length: { in: 2..100 }, uniqueness: { case_sensitive: false }
  # EVT-01: where the events go; none, and the software reads them (EVT-05).
  normalizes :events_url, with: ->(url) { url.strip.presence }
  validate :events_url_of_a_host, if: :events_url

  # EXT-01: the systems by name, for a text of 2 characters or more and a state.
  def self.list(text: nil, state: nil)
    systems = order(:name)
    systems = systems.where(active: state == "active") if STATES.include?(state)
    systems = systems.where("name ILIKE ?", "%#{sanitize_sql_like(text.strip)}%") if text.to_s.strip.length >= 2
    systems
  end

  # EVT-02: a new key comes with a new signing secret.
  def issue_api_key
    self.secret_seed = SecureRandom.base58(32)
    super
  end

  # EVT-02: worked out from the random number and the secret key of the
  # application, so that the database alone holds neither the secret nor
  # what makes it.
  def signing_secret
    return unless secret_seed

    "whsec_#{Base64.strict_encode64(Rails.application.key_generator.generate_key("external_system #{secret_seed}", 32))}"
  end

  # EVT-03: the events neither taken nor given up yet.
  def waiting_events = outbound_events.where(delivered_at: nil, failed_at: nil)

  def failed_events = outbound_events.where.not(failed_at: nil)

  # EXT-01: how much the system registers now.
  def calls_in_week = calls.where(received_at: 7.days.ago..).count

  def kept_reason = I18n.t("models.external_system.kept_by_calls", count: calls.count)

  private

  # https, or on a local installation http of this computer, for the test
  # program (bin/event-receiver).
  def events_url_of_a_host
    address = URI.parse(events_url)
    local = Rails.env.local? && address.scheme == "http" && address.hostname.in?(%w[ 127.0.0.1 localhost ::1 ])
    return if events_url.length <= 500 && address.hostname.present? && (address.scheme == "https" || local)

    errors.add(:events_url, :address)
  rescue URI::InvalidURIError
    errors.add(:events_url, :address)
  end

  def without_calls
    return unless calls.exists?

    errors.add(:base, kept_reason)
    throw :abort
  end
end
