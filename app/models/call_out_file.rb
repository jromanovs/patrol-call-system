require "csv"

# EXP-02: the call-outs as a file a spreadsheet opens with Latvian letters: in
# UTF-8 with a byte order mark, its fields separated by ";". A value a
# spreadsheet would run as a formula is written after a "'".
class CallOutFile
  RUNS = /\A[=+\-@\t\r]/
  COLUMNS = %i[ number call partner direction site kind received offered accepted arrived completed minutes status outcome
                reason result partner_result ].freeze

  def initialize(handovers)
    @handovers = handovers
  end

  def text
    "\uFEFF" + CSV.generate(col_sep: ";") do |csv|
      csv << COLUMNS.map { |column| I18n.t("call_outs.file.#{column}") }
      @handovers.each { |handover| csv << values(CallOutRow.new(handover)).map { |value| safe(value) } }
    end
  end

  private

  def values(row)
    handover = row.handover
    [ handover.number, handover.call_id, handover.partner.name, row.direction, row.site, handover.call.summary,
      *[ handover.call.received_at, handover.offered_at, handover.accepted_at, handover.arrived_at, handover.completed_at ]
        .map { |time| time && I18n.l(time) },
      row.minutes, row.status, row.outcome, handover.reason, row.result, row.partner_result ]
  end

  def safe(value)
    text = value.to_s
    text.match?(RUNS) ? "'#{text}" : text
  end
end
