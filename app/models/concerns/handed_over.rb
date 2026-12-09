# HND-01 ... HND-14: a call handed over to partners, or taken from one. A
# call taken from a partner names the partner's site, or carries a copy of
# the site's data, in place of a site of ours (BR-1); a call without an own
# car follows its handovers (BR-31).
module HandedOver
  extend ActiveSupport::Concern

  included do
    belongs_to :partner_site, optional: true
    has_many :handovers, dependent: :delete_all

    validate :partner_place_given, if: -> { at_site? && from_partner? && guarded_site.nil? }
    # HND-05, BR-28: a step of a call taken from a partner is told to it; a
    # cancelled call withdraws its handovers that can still be withdrawn.
    after_update_commit :tell_handovers, if: :saved_change_to_status?
  end

  # HND-03: the partner's site of a call taken from a partner, as it came.
  def partner_given = partner_site ? partner_site.details.merge("address_text" => partner_site.address_text) : site_copy.to_h

  def partner_place = partner_given["name"].presence || partner_given["address_text"]

  # FIL-01, #285: the site whose pictures the call shows, ours or the one a
  # partner gave; a copy of a site that came with a call has none.
  def pictured_site = guarded_site || partner_site

  # #287: the address beside the name; a site without a name is named by
  # its address, which then stands once.
  def place_detail = (partner_given["address_text"] if partner_given["name"].present?)

  # BR-27: the number of the site at the partner, only when its rules give it;
  # the reference of a site of its list is for matching, not for its people.
  def partner_site_number = partner_given["number"]

  def handover_taken = handovers.received.first

  # BR-31: who serves the call: its own car, or the partner that sent one.
  def serving = patrol_car&.call_sign || handovers.sent.where.not(dispatched_at: nil).order(:dispatched_at).first&.partner&.name

  # BR-31: the furthest step a contractor told, or waiting again when no
  # handover can be carried out.
  def follow_handovers
    return if patrol_car_id || !status.in?(Call::ACTIVE)

    carried = handovers.sent.where(status: %w[ offered accepted on_scene completed ]).to_a
    if carried.any? { |handover| handover.on_scene? || handover.completed? }
      follow(:on_scene, arrived_at: carried.filter_map(&:arrived_at).min)
    elsif (crew = carried.filter_map(&:crew_accepted_at).min)
      follow(:accepted, accepted_at: crew)
    elsif (sent = carried.filter_map(&:dispatched_at).min)
      follow(:dispatched, dispatched_at: sent)
    else
      follow(:pending, dispatched_at: nil, accepted_at: nil, arrived_at: nil)
    end
  end

  private

  def partner_place_given
    errors.add(:base, :no_partner_place) if partner_site.nil? && site_copy.blank?
  end

  # A step told comes in its order; a call that waits again, or a step told
  # out of its order, is written as it is and the boards are told.
  def follow(status, times)
    return if self.status == status.to_s

    if can_move_to?(status) then update!(status:, **times)
    else
      update_columns(status: Call.statuses.fetch(status.to_s), **times)
      Turbo::StreamsChannel.broadcast_refresh_later_to(:board)
    end
  end

  def tell_handovers
    handovers.received.live.first&.report(self) if from_partner?
    return unless cancelled?

    handovers.sent.live.each do |handover|
      handover.withdraw!(cancellation_reason)
    rescue Handover::Refused
      next
    end
  end
end
