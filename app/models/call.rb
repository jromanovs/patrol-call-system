# A call to the monitoring centre (2.6). Only the subclasses AlarmCall,
# ClientCall and SosCall are saved; this class holds what they share.
class Call < ApplicationRecord
  ACTIVE = %w[ pending dispatched accepted on_scene ].freeze
  # CRW-06: the reminders of a call not accepted, one a minute; after the
  # last the call shows as unanswered.
  REMINDERS = 5
  # DYN-10: a call is fresh for its first seconds in the system, long enough
  # for every open board to have shown its card with the pulse.
  FRESH = 15.seconds
  # 2.10: when the first car arrived, the call's own or a further one.
  FIRST_ARRIVAL = "LEAST(calls.arrived_at, (SELECT MIN(backups.arrived_at) FROM backups " \
                  "WHERE backups.call_id = calls.id))".freeze

  # BR-21: a crew's SOS has no site and, sent by a phone, nobody who
  # registered it; every other call has both.
  belongs_to :guarded_site, optional: true
  belongs_to :registered_by, class_name: "User", optional: true
  belongs_to :patrol_car, optional: true
  belongs_to :dispatched_by, class_name: "User", optional: true
  # BR-21: the car that asks for help, and who saw its signal.
  belongs_to :raised_by, class_name: "PatrolCar", optional: true
  belongs_to :acknowledged_by, class_name: "User", optional: true
  # #178: who reported the result of the crew, and who closed the call.
  belongs_to :reported_by, class_name: "User", optional: true
  belongs_to :closed_by, class_name: "User", optional: true
  # EXT-02: the external system whose key registered the call.
  belongs_to :external_system, optional: true
  # CRW-07, BR-18: where the crew's phone was at its steps, gone with the call.
  has_many :step_positions, dependent: :delete_all
  # BR-22: the further cars sent to the call, gone with it.
  has_many :backups, dependent: :delete_all
  # CRW-10, BR-19: the crew's photos, their files gone with them.
  has_many :photos, class_name: "CallPhoto", dependent: :destroy

  include StatusTransitions
  include HandedOver

  enum :priority, { low: 0, normal: 1, high: 2, critical: 3 }, validate: true
  # Accepted came later; its value is new, its place is in the order of the life of a call.
  enum :status, { pending: 0, dispatched: 1, accepted: 5, on_scene: 2, closed: 3, cancelled: 4 }, validate: true
  enum :outcome, { false_alarm: 0, intrusion_confirmed: 1, fire_confirmed: 2, technical_fault: 3, other: 4,
                   help_given: 5 }, validate: { allow_nil: true }
  # #178: the outcome the crew reports, of the same names, until the call is closed.
  enum :reported_outcome, outcomes, prefix: :reported, validate: { allow_nil: true }
  # BR-24: where the call came from, set when it is registered and never changed.
  enum :origin, { user: 0, system: 1, partner: 2, crew: 3 }, prefix: :from, validate: true
  # EXT-02, BR-25: the system and its number of the alarm, never changed either.
  attr_readonly :origin, :external_system_id, :external_id

  transitions pending: %i[ dispatched cancelled ], dispatched: %i[ accepted on_scene cancelled ],
              accepted: %i[ on_scene cancelled ], on_scene: :closed

  attribute :received_at, default: -> { Time.current }

  # EVT-01: the external system that registered the call is told of it and of
  # each of its steps.
  after_create_commit -> { OutboundEvent.tell(self, "call.created") }, if: :from_system?
  after_update_commit -> { OutboundEvent.tell(self, OutboundEvent::KINDS.fetch(status)) },
                      if: -> { from_system? && saved_change_to_status? }

  # DYN-01: every open board reloads its content after any change of a call.
  broadcasts_refreshes_to ->(_call) { :board }

  validates :type, presence: true
  validates :guarded_site, presence: { message: :required }, if: -> { at_site? && !from_system? && !from_partner? }
  # EXT-02, EXT-04: an external system names the site by the number it knows
  # it by; what it sent is told back when no site has that number.
  attribute :site_ref, :string
  validate :site_of_ref, if: -> { at_site? && from_system? }
  # BR-24: an external system or a partner registers a call, not a user.
  validates :registered_by, presence: { message: :required }, if: -> { at_site? && from_user? }
  validates :origin, exclusion: { in: %w[ crew ] }, if: :at_site?
  # EXT-02, BR-25: a call of an external system has the system and its number
  # of the alarm, once for that system; no other call has either.
  with_options if: :from_system? do
    validates :external_system, :external_id, presence: true
    validates :external_id, uniqueness: { scope: :external_system_id }
  end
  validates :external_system, :external_id, absence: true, unless: :from_system?
  validates :external_id, length: { maximum: 100 }
  validates :received_at, presence: true
  # UPD-09, UPD-10: what a closing or a cancellation says is kept apart from
  # the description, and may be as long.
  validates :description, :closing_note, :cancellation_reason, length: { maximum: 1000 }
  # #291: a note kept before the limit does not stop the steps of its call.
  validates :reported_note, length: { maximum: 1000 }, if: :will_save_change_to_reported_note?
  validate :received_at_not_in_future
  validate :outcome_of_its_kind
  validate :reported_outcome_of_its_kind
  validate :contract_active, on: :create
  validate :still_active, on: :update
  # Before the records of the call go: a refusal must not have deleted them,
  # also where nothing would roll that back.
  before_destroy :deletable_only, prepend: true

  # DSP-03: a crew's SOS first, then critical first, then the longest wait.
  scope :on_board, lambda {
    where(status: ACTIVE).in_order_of(:type, %w[ SosCall ], filter: false).order(priority: :desc, received_at: :asc)
  }

  def self.policy_class = CallPolicy

  # 2.6: the class is abstract. What a call is, in a few words and in
  # detail, every kind of call says of itself; the pages that show a call
  # ask any call for them.
  def summary = left_to_subclasses(:summary)

  def detail = left_to_subclasses(:detail)

  # Where the call is: the name of its site, its words in a heading, the
  # district whose cars are offered first, and what a route leads to.
  def place = guarded_site ? guarded_site.name : partner_place

  def title = I18n.t("models.call.title", summary:, place:)

  def district = guarded_site&.district

  # HND-03: a call taken from a partner leads to the coordinates of its site.
  def destination = guarded_site ? guarded_site.address : (self if latitude)

  # UPD-09: the outcomes offered at closing; Help given is for a crew's SOS.
  def outcome_choices = self.class.outcomes.keys - %w[ help_given ]

  def waiting_minutes(now = Time.current) = ((now - received_at) / 60).floor

  # #178: the crew has reported its result; the dispatcher closes the call.
  def reported? = reported_at.present?

  # #199: how long a call has waited for a car against the administrator's
  # minutes; a call that has its car has no level.
  def wait_level(setting, now = Time.current)
    return unless pending?

    minutes = waiting_minutes(now)
    if minutes >= setting.overdue_minutes then "overdue"
    elsif minutes >= setting.warn_minutes then "warning"
    else "none"
    end
  end

  # DYN-10: counted from the moment the call was registered, not from the
  # time it is said to have been received, which may lie earlier.
  def fresh? = created_at.present? && created_at > FRESH.ago

  # 2.10: how long the client waited until the first car arrived.
  def response_minutes
    first = [ arrived_at, *backups.map(&:arrived_at) ].compact.min
    first && ((first - received_at) / 60).round(1)
  end

  # 2.10: how long the call took, or has taken so far while it is active.
  def handling_minutes(now = Time.current) = (((closed_at || now) - received_at) / 60).floor

  # DSP-03, DSP-05, CRW-06: where the car of an active call is: none yet; sent
  # and not accepted, unanswered once the reminders are over; accepted and on
  # the way; on site, unless its crew marked Arrived far from the site or its
  # phone gave no position (CRW-09).
  def arrival(now = Time.current)
    case status
    when "pending" then "waiting"
    # CRW-06, BR-31: only a crew of ours is reminded; a partner's is not.
    when "dispatched" then patrol_car && dispatch_minutes(now) >= REMINDERS ? "unanswered" : "sent"
    when "accepted" then "on-the-way"
    when "on_scene" then on_site
    end
  end

  # DSP-03: since when the call is where its arrival says.
  def arrival_since
    { "pending" => received_at, "dispatched" => dispatched_at, "accepted" => accepted_at, "on_scene" => arrived_at }[status]
  end

  # CRW-07: where the phone of the crew of the call's own car was at Arrived;
  # none when the dispatcher recorded the arrival.
  def arrival_position = step_positions.find { |position| position.arrival? && position.backup_id.nil? }

  def dispatch_minutes(now = Time.current) = ((now - dispatched_at) / 60).floor

  # #179: accepted only after the last reminder (CRW-06).
  def accepted_late? = accepted_at.present? && dispatched_at.present? && accepted_at - dispatched_at >= REMINDERS.minutes

  def acceptance_minutes(now = Time.current) = ((now - accepted_at) / 60).floor

  # BR-23: kept while it was received within the period the administrator
  # set; days are those of Riga.
  def kept? = received_at.to_date >= Setting.current.calls_kept_from

  # The last day it is kept; from the next one it can be deleted. Months are
  # those of the calendar, so the day is found, not computed.
  def kept_until
    months = Setting.current.call_months
    day = received_at.to_date >> months
    day += 1 until (day << months) > received_at.to_date
    day - 1
  end

  private

  def left_to_subclasses(word) = raise(NotImplementedError, "#{Call} leaves #{word} to its subclasses")

  def at_site? = true

  # UPD-09: an outcome the enumeration knows, but not for this kind of call.
  def outcome_of_its_kind
    return if outcome.nil? || outcome_choices.include?(outcome) || !self.class.outcomes.key?(outcome)

    errors.add(:outcome, outcome_refusal)
  end

  # #178: the outcome a crew reports follows the same rule.
  def reported_outcome_of_its_kind
    return if reported_outcome.nil? || outcome_choices.include?(reported_outcome)

    errors.add(:reported_outcome, outcome_refusal)
  end

  def outcome_refusal = :only_for_sos

  def on_site
    position = arrival_position
    if position&.far? then "far"
    elsif position&.known? == false then "no-position"
    else "on-site"
    end
  end

  def site_of_ref
    errors.add(:site_ref, site_ref.blank? ? :blank : :unknown, ref: site_ref) unless guarded_site
  end

  def received_at_not_in_future
    errors.add(:received_at, :in_future) if received_at&.future?
  end

  # BR-1, ADD-08
  def contract_active
    return unless guarded_site&.suspended?

    errors.add(:base, :contract_suspended, contract: guarded_site.contract_number)
  end

  # BR-7
  def still_active
    errors.add(:base, :finished) unless status_in_database.in?(ACTIVE)
  end

  # BR-8, BR-23: an active call is never deleted, and a finished one not
  # while it is kept; the first reason is the one told.
  def deletable_only
    if status_in_database.in?(ACTIVE) then errors.add(:base, :active)
    elsif kept? then errors.add(:base, :kept, day: I18n.l(kept_until))
    else return
    end

    throw :abort
  end
end
