# PRT-01: what the list and the panel of a partner tell of it.
module PartnersHelper
  # Stopped for an inactive partner; it works once its key for us is entered.
  def partner_exchange(partner)
    if !partner.active? then "stopped"
    elsif partner.ready? then "works"
    else "waits"
    end
  end

  # PRT-09: whether the partner takes our calls, as its rules told; or not yet.
  def partner_takes_calls(partner)
    told = partner.their_rules["accepts_calls"]
    t("partners.panel.#{told.nil? ? 'not_told' : (told ? 'yes' : 'no')}")
  end

  # BR-9: a partner that exchanged with us is made inactive, not deleted.
  def partner_exchanged?(partner)
    [ partner.site_shares, partner.partner_sites, partner.outbound_events, partner.exchange_records ].any?(&:exists?)
  end

  # PRT-03, PRT-04: a tick for each value of a rule, with its words.
  def partner_ticks(form, name, values)
    choices = values.map { |value| [ value, t("partners.form.#{name}.#{value}") ] }
    form.collection_check_boxes(name, choices, :first, :last) do |box|
      tag.label(class: "field-checkbox") { box.check_box + tag.span(box.text, class: "field-text") }
    end
  end

  # The three parts of a partner: the facts, then the forms of the rules.
  def partner_tabs(partner, current)
    paths = { "partner" => partners_path(partner: partner.id), "give" => edit_partner_path(partner, part: "give"),
              "return" => edit_partner_path(partner, part: "return") }
    tag.nav(class: "tabs inpanel", aria: { label: t("partners.panel.parts") }) do
      safe_join(paths.map do |part, path|
        link_to t("partners.panel.part.#{part}"), path, aria: { current: ("page" if part == current) }, data: { turbo_action: "replace" }
      end)
    end
  end
end
