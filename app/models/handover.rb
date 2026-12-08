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

  belongs_to :call
  belongs_to :partner
  belongs_to :parent, class_name: "Handover", optional: true

  enum :direction, { sent: 0, received: 1 }, validate: true
  enum :status, { offered: 0, accepted: 1, rejected: 2, withdrawn: 3, recalled: 4, on_scene: 5, completed: 6, failed: 7 },
       validate: true
  transitions offered: %i[ accepted rejected withdrawn failed ], accepted: %i[ rejected withdrawn recalled on_scene ],
              on_scene: :completed

  attribute :number, default: -> { SecureRandom.uuid }
  attribute :offered_at, default: -> { Time.current }
  validates :number, presence: true, uniqueness: { scope: :direction }
  validates :reason, length: { maximum: 1000 }

  scope :live, -> { where(status: LIVE) }

  # HND-01, HND-14: the principal hands the call over; a call taken from a
  # partner keeps the handover it came with as the parent.
  def self.offer(call, partner)
    create!(call:, partner:, direction: :sent, parent: call.handovers.received.first).tap do |handover|
      handover.tell("handover.offered", HandoverMessage.offer(handover))
    end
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
    when "dispatched" then reach(:dispatched_at, "handover.dispatched", accepted: offered?)
    when "accepted" then reach(:crew_accepted_at, "handover.crew_accepted")
    when "on_scene" then reach(:arrived_at, "handover.arrived", status: :on_scene)
    when "closed" then reach(:completed_at, "handover.completed", status: :completed)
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

  def reach(time, kind, status: nil, accepted: false)
    changes = { time => Time.current }
    changes.merge!(status: :accepted, accepted_at: Time.current) if accepted
    changes[:status] = status if status
    update!(changes)
    tell(kind, { "number" => number })
  end

  # A call the contractor cancels itself, before its crew is on site, is a
  # refusal for the principal.
  def refuse_cancelled(call)
    update!(status: :rejected, ended_at: Time.current, reason: call.cancellation_reason)
    tell("handover.rejected", { "number" => number, "reason" => call.cancellation_reason })
  end
end
