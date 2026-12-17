# #322: the devices signed in to the account, on the profile.
module ProfilesHelper
  def device_name(session)
    t("devices.name", browser: t("devices.browsers.#{session.browser}"), system: t("devices.systems.#{session.operating_system}"))
  end

  # The line under the name: this device, the address the device signed in
  # from when it is known, and the last use.
  def device_note(session)
    here = session == Current.session
    used = here ? t("profiles.show.in_use") : t("profiles.show.last_used", time: l(session.updated_at))
    safe_join([ (tag.span(t("profiles.show.this_device"), class: "this-device") if here), session.ip_address, used ].compact, ", ")
  end
end
