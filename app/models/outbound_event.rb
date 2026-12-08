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

  # PRT-05: a message goes to an external system or to a partner's installation.
  belongs_to :external_system, optional: true
  belongs_to :partner, optional: true

  validates :kind, :body, presence: true
  validate { errors.add(:base, :one_party) unless external_system.nil? ^ partner.nil? }

  # The step of the call never waits for the recipient.
  after_create_commit -> { OutboundEventJob.perform_later(self) }, if: :sendable?

  def self.tell(call, kind)
    times = TIMES.to_h { |step| [ step.to_s, call.public_send(step)&.iso8601 ] }
    create!(external_system: call.external_system, kind:,
            body: { "call" => { "id" => call.id, "external_id" => call.external_id, "status" => call.status,
                                "car" => call.patrol_car&.call_sign, "outcome" => call.outcome, **times } })
  end

  def payload = { "id" => id, "type" => kind, "timestamp" => created_at.iso8601, "data" => body }

  def recipient = external_system || partner

  def reference
    about = body["call"] ? "call #{body.dig('call', 'id')}" : ("site #{body['site_ref']}" if body["site_ref"])
    [ "event #{id}", about ].compact.join(", ")
  end

  # One sending, recorded with its answer (EVT-06); a refused one queues the
  # next, and the last refused gives the event up.
  def deliver
    return unless sendable?

    now = Time.current
    status = post(now)
    recipient.exchange_records.create!(direction: :sent, kind:, status:, reference:, at: Time.current)
    settle(status, now)
    OutboundEventJob.set(wait_until: next_attempt_at).perform_later(self) if next_attempt_at
  end

  private

  # EVT-02, PRT-05: signed with the secret of the system, or with the key and
  # secret the partner gave.
  def post(now)
    text = payload.to_json
    return Webhook.post(external_system.events_url, Webhook.headers(external_system.signing_secret, "evt_#{id}", now, text), text) unless partner

    Webhook.post(partner.message_url, Webhook.headers(partner.outbound_secret, "evt_#{id}", now, text, key: partner.outbound_key), text)
  end

  # EVT-03: taken, sent again after its wait, or given up after the last; a
  # message a partner refused is not sent again (HND-04). A handover never
  # taken has failed (HND-13).
  def settle(status, now)
    taken = status&.between?(200, 299)
    wait = WAITS[attempts] unless taken || refused?(status)
    update!(attempts: attempts + 1, delivered_at: (now if taken), next_attempt_at: wait && now + wait,
            failed_at: (now unless taken || wait))
    partner.handovers.sent.find_by(number: body["number"])&.fail! if failed_at && kind == "handover.offered"
    disagreed if status == 422
  end

  # HND-16: a message about a handover the partner refused; the two
  # installations disagree about it.
  def disagreed
    return unless kind.start_with?("handover.") && kind != "handover.offered"

    handover = partner.handovers.find_by(number: body["number"])
    HandoverSyncJob.perform_later(handover) if handover
  end

  def refused?(status) = partner.present? && status.to_i.between?(400, 499) && [ 408, 429 ].exclude?(status)

  def sendable?
    return false if delivered_at || failed_at
    return partner.ready? if partner

    external_system.active? && external_system.events_url.present? && external_system.signing_secret.present?
  end
end
