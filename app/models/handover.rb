# HND-01 ... HND-14: one call handed over to one partner, or taken from one.
# The principal offers and withdraws; the contractor accepts, refuses and
# tells the steps of its car. Each installation keeps its own record of the
# handover under the same number and tells the other each change (HND-09).
class Handover < ApplicationRecord
  include StatusTransitions

  Refused = Class.new(StandardError)

  # HND-09: what the contractor tells, and the step it is for the principal.
  STEPS = %w[ handover.accepted handover.dispatched handover.crew_accepted handover.arrived handover.completed
              handover.rejected ].freeze
  LIVE = %w[ offered accepted on_scene ].freeze
  RESULTS = { carried_out: 0, recalled: 1, not_made: 2 }.freeze
  # BR-29: the result each status that has ended suggests.
  SUGGESTED = { "completed" => "carried_out", "recalled" => "recalled", "rejected" => "not_made", "withdrawn" => "not_made",
                "failed" => "not_made" }.freeze
  # BR-30: the period of each live status, the step it counts from, and its words.
  PERIODS = { "offered" => %i[ accept_minutes offered_at accept ], "accepted" => %i[ arrival_minutes accepted_at arrive ],
              "on_scene" => %i[ completion_minutes arrived_at complete ] }.freeze

  belongs_to :call
  belongs_to :partner
  belongs_to :parent, class_name: "Handover", optional: true
  belongs_to :sent_by, class_name: "User", optional: true

  enum :direction, { sent: 0, received: 1 }, validate: true
  enum :status, { offered: 0, accepted: 1, rejected: 2, withdrawn: 3, recalled: 4, on_scene: 5, completed: 6, failed: 7 },
       validate: true
  enum :contractor_outcome, Call.outcomes, prefix: :contractor, validate: { allow_nil: true }
  enum :result, RESULTS, prefix: true, validate: { allow_nil: true }
  enum :partner_result, RESULTS, prefix: true, validate: { allow_nil: true }
  transitions offered: %i[ accepted rejected withdrawn failed ], accepted: %i[ rejected withdrawn recalled on_scene ],
              on_scene: :completed

  attribute :number, default: -> { SecureRandom.uuid }
  attribute :offered_at, default: -> { Time.current }
  validates :number, presence: true, uniqueness: { scope: :direction }
  validates :reason, length: { maximum: 1000 }

  scope :live, -> { where(status: LIVE) }

  # HND-12: the board learns when a period of the partner passes.
  after_save_commit :plan_period, if: -> { sent? && (previously_new_record? || saved_change_to_status?) }

  # HND-01, HND-14: the principal hands the call over; a call taken from a
  # partner keeps the handover it came with as the parent.
  def self.offer(call, partner, by: nil)
    parent = call.handovers.received.first
    create!(call:, partner:, direction: :sent, parent:, sent_by: by).tap do |handover|
      handover.tell("handover.offered", HandoverMessage.offer(handover))
      parent&.tell_forwarded(partner)
    end
  end

  # HND-14, BR-27: the first principal learns of the further company only by
  # the rule of what is returned to it.
  def tell_forwarded(further)
    tell("handover.forwarded", { "number" => number, "forwarded_to" => further.name }) if returns?("forwarded_to")
  end

  # BR-27: what this installation returns about a call it took from the partner.
  def returns?(field) = partner.returned_fields.include?(field)

  # HND-12, BR-30: the period of the partner that has passed, in words; it
  # changes nothing.
  def overdue(now = Time.current)
    name, from, words = PERIODS[status]
    return unless sent? && name

    minutes = partner.public_send(name)
    start = public_send(from)
    I18n.t("models.handover.overdue.#{words}", minutes:) if minutes && start && now - start >= minutes.minutes
  end

  def suggested_result = SUGGESTED[status]

  # EXP-01, BR-29: the result marked, or else the one the status suggests.
  def final_result = result || suggested_result

  # HND-15, BR-29: the result for this installation; the partner shows it
  # beside its own.
  def mark!(value)
    update!(result: value)
    tell("handover.result", { "number" => number, "result" => result })
  end

  # HND-10: a photo of the contractor's crew goes as a copy by the rule.
  def tell_photo(photo)
    return unless returns?("photos")

    tell("handover.photo", { "number" => number, "content_type" => photo.image.content_type,
                             "file" => Base64.strict_encode64(photo.image.download) })
  end

  # HND-11: what the principal requires before its call is closed, missing.
  def missing_for_close
    rules = partner.their_rules
    missing = []
    missing << I18n.t("models.handover.missing.arrival_position") if rules["requires_arrival_position"] && !call.arrival_position&.known?
    missing << I18n.t("models.handover.missing.photo") if rules["requires_photo"] && call.photos.none?
    I18n.t("models.handover.missing.sentence", partner: partner.name, missing: missing.to_sentence) if missing.any?
  end

  def live? = LIVE.include?(status)

  # BR-28: withdrawn before the contractor sent a car, recalled after, and
  # not at all once its crew is on site.
  def withdrawal
    return unless offered? || accepted?

    dispatched_at ? "recalled" : "withdrawn"
  end

  # HND-07, HND-08: the principal withdraws; the contractor is told.
  def withdraw!(reason)
    to = withdrawal or raise Refused, I18n.t("models.handover.on_site")
    update!(status: to, ended_at: Time.current, reason: reason.presence)
    tell("handover.withdrawn", { "number" => number, "reason" => reason.presence })
    call.follow_handovers
  end

  # HND-05: the contractor's dispatcher takes the call, or refuses it with a
  # reason, which cancels it.
  def accept!
    update!(status: :accepted, accepted_at: Time.current)
    tell("handover.accepted", { "number" => number })
  end

  def refuse!(reason)
    raise Refused, I18n.t("models.handover.no_reason") if reason.blank?

    update!(status: :rejected, ended_at: Time.current, reason:)
    CallStep.new(call, nil).cancel(reason)
    tell("handover.rejected", { "number" => number, "reason" => reason })
  end

  # HND-05: a step of the contractor's own call, told to the principal.
  def report(call)
    case call.status
    when "dispatched" then reach(:dispatched_at, "handover.dispatched", accepted: offered?, **CallOut.new(self, call).dispatched)
    when "accepted" then reach(:crew_accepted_at, "handover.crew_accepted")
    when "on_scene" then reach(:arrived_at, "handover.arrived", status: :on_scene, **CallOut.new(self, call).arrived)
    when "closed" then reach(:completed_at, "handover.completed", status: :completed, **CallOut.new(self, call).completed)
    when "cancelled" then refuse_cancelled(call)
    end
  end

  # HND-13: a handover its partner never took.
  def fail!
    update!(status: :failed, ended_at: Time.current)
    call.follow_handovers
  end

  def tell(kind, body) = partner.tell(kind, body)

  private

  def reach(time, kind, status: nil, accepted: false, **fields)
    changes = { time => Time.current }
    changes.merge!(status: :accepted, accepted_at: Time.current) if accepted
    changes[:status] = status if status
    update!(changes)
    tell(kind, { "number" => number, **fields })
  end

  def plan_period
    name, from, = PERIODS[status]
    minutes = name && partner.public_send(name)
    start = name && public_send(from)
    HandoverPeriodJob.set(wait_until: start + minutes.minutes + 1.second).perform_later(self) if minutes && start
  end

  # A call the contractor cancels itself, before its crew is on site, is a
  # refusal for the principal.
  def refuse_cancelled(call)
    update!(status: :rejected, ended_at: Time.current, reason: call.cancellation_reason)
    tell("handover.rejected", { "number" => number, "reason" => call.cancellation_reason })
  end
end
