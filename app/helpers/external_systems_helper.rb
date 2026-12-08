# EVT-01, EVT-03: what the panel of an external system tells of its events.
module ExternalSystemsHelper
  # The last event given up, and those that wait with the time of the next
  # sending; all delivered when neither; kept for reading without an address.
  def events_words(system)
    events = system.outbound_events
    return t("external_systems.panel.no_events") unless events.exists?
    return t("external_systems.panel.kept_events", count: events.count) unless system.events_url

    words = [ failed_words(system), waiting_words(system) ].compact
    words.empty? ? t("external_systems.panel.all_delivered") : words.join(" ")
  end

  private

  def failed_words(system)
    failed = system.failed_events.order(:failed_at).last or return
    t("external_systems.panel.failed", count: system.failed_events.count, kind: failed.kind,
                                       call: failed.body.dig("call", "id"), time: l(failed.failed_at))
  end

  def waiting_words(system)
    waiting = system.waiting_events
    return unless waiting.exists?

    next_at = waiting.minimum(:next_attempt_at)
    return t("external_systems.panel.waiting", count: waiting.count) unless next_at

    t("external_systems.panel.waiting_until", count: waiting.count, time: l(next_at))
  end
end
