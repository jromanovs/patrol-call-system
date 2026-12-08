# EXP-01, EXP-02: a handover in the words of the list and of the file.
class CallOutRow
  attr_reader :handover

  def initialize(handover)
    @handover = handover
  end

  def number = handover.number.first(8)

  # The site's number and name, and its city: of our site, or of the
  # partner's site the call came with.
  def site
    number, name, address = place
    city = address.to_s.split(", ").reject { |part| part.match?(/\ALV-\d{4}\z/) }.drop(1).last
    [ [ number, name ].compact_blank.join(" "), city ].compact_blank.join(", ")
  end

  def direction = I18n.t("call_outs.directions.#{handover.direction}")

  # The minutes from the receipt of the call to the arrival of the partner's crew.
  def minutes
    return unless handover.arrived_at

    ((handover.arrived_at - handover.call.received_at) / 60).round
  end

  def result = I18n.t("call_outs.results.#{handover.final_result || 'in_progress'}")

  def partner_result = (I18n.t("call_outs.results.#{handover.partner_result}") if handover.partner_result)

  def status = I18n.t("enums.handover.status.#{handover.status}")

  def outcome
    outcome = handover.sent? ? handover.contractor_outcome : handover.call.outcome
    I18n.t("enums.call.outcome.#{outcome}") if outcome
  end

  private

  def place
    call = handover.call
    return [ call.guarded_site.number, call.guarded_site.name, call.guarded_site.address&.full_address ] if call.guarded_site
    return [ call.partner_site.site_ref, call.partner_site.details["name"], call.partner_site.address_text ] if call.partner_site

    copy = call.site_copy.to_h
    [ copy["number"], copy["name"], copy["address_text"] ]
  end
end
