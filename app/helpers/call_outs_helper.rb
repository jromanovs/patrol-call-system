# EXP-01, EXP-04: the words of the call-outs of partners.
module CallOutsHelper
  # "5 call-outs: 2 carried out, 1 recalled", in the order of the results.
  def call_out_totals(totals)
    count = totals.values.sum
    parts = CallOutList::RESULTS.filter_map do |result|
      "#{totals[result]} #{t("call_outs.results.#{result}").downcase_first}" if totals[result]
    end
    [ t("call_outs.index.count", count:), parts.join(", ") ].compact_blank.join(": ")
  end

  def comparison_words(comparison, compared)
    partner = comparison.partner.name
    return t("call_outs.index.not_answered", partner:) unless compared
    return t("call_outs.index.agree", count: comparison.count, partner:) if compared.agree?

    t("call_outs.index.differ", count: compared.differences.size + compared.only_there.size, partner:)
  end
end
