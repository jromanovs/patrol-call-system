# EVT-01, EVT-03: a message to an external system of what became of a call it
# registered. It is sent at once, and again on a schedule until the recipient
# takes it or it is given up; without an address it is kept for the system
# to read (EVT-05).
class OutboundEvent < ApplicationRecord
  # EVT-03: the waits before each sending after a refused one.
  WAITS = [ 0.seconds, 5.seconds, 5.minutes, 30.minutes, 2.hours, 5.hours, 10.hours, 14.hours, 20.hours, 24.hours ].freeze
  # EVT-01: the event of each status a call comes to.
  KINDS = { "dispatched" => "call.dispatched", "accepted" => "call.accepted", "on_scene" => "call.arrived",
            "closed" => "call.closed", "cancelled" => "call.cancelled" }.freeze
  TIMES = %i[ received_at dispatched_at accepted_at arrived_at closed_at ].freeze

  belongs_to :external_system

  validates :kind, :body, presence: true

  # The step of the call never waits for the recipient.
  after_create_commit -> { OutboundEventJob.perform_later(self) }, if: -> { external_system.events_url }

  def self.tell(call, kind)
    times = TIMES.to_h { |step| [ step.to_s, call.public_send(step)&.iso8601 ] }
    create!(external_system: call.external_system, kind:,
            body: { "call" => { "id" => call.id, "external_id" => call.external_id, "status" => call.status,
                                "car" => call.patrol_car&.call_sign, "outcome" => call.outcome, **times } })
  end

  def payload = { "id" => id, "type" => kind, "timestamp" => created_at.iso8601, "data" => body }

  def reference = "event #{id}, call #{body.dig('call', 'id')}"

  # One sending, recorded with its answer (EVT-06); a refused one queues the
  # next, and the last refused gives the event up.
  def deliver
    return unless sendable?

    now = Time.current
    status = post(now)
    external_system.exchange_records.create!(direction: :sent, kind:, status:, reference:, at: Time.current)
    settle(status&.between?(200, 299), now)
    OutboundEventJob.set(wait_until: next_attempt_at).perform_later(self) if next_attempt_at
  end

  private

  def post(now)
    text = payload.to_json
    Webhook.post(external_system.events_url, Webhook.headers(external_system.signing_secret, "evt_#{id}", now, text), text)
  end

  # EVT-03: taken, sent again after its wait, or given up after the last.
  def settle(taken, now)
    wait = WAITS[attempts] unless taken
    update!(attempts: attempts + 1, delivered_at: (now if taken), next_attempt_at: wait && now + wait,
            failed_at: (now unless taken || wait))
  end

  def sendable?
    delivered_at.nil? && failed_at.nil? && external_system.active? && external_system.events_url && external_system.signing_secret
  end
end
