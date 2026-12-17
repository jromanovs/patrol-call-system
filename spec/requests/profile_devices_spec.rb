require "rails_helper"

# #322: as on the devices page of a Google account, a sign-in does not end by
# itself; the profile lists the devices signed in to the account, and the
# user signs out of any other of them.
RSpec.describe "The devices signed in to the account (USR-05)" do
  include_context "without the seeded records"

  let(:mac) { "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36" }
  let(:samsung) do
    "Mozilla/5.0 (Linux; Android 14; SM-S921B) AppleWebKit/537.36 (KHTML, like Gecko) SamsungBrowser/26.0 " \
      "Chrome/122.0.0.0 Mobile Safari/537.36"
  end
  let(:iphone) do
    "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 " \
      "Mobile/15E148 Safari/604.1"
  end
  let(:user) { create(:user) }

  def page = response.parsed_body

  def devices = page.at_css("main section[aria-labelledby=profile-devices-title]")

  # Each row: the name, the line under it, and the button with its address.
  def rows
    devices.css("li").map do |row|
      button = row.at_css("form button")
      [ row.at_css(".device-name").text.squish, row.at_css(".note").text.squish,
        button && [ button.text.squish, row.at_css("form")[:action] ] ]
    end
  end

  def signed_in_on(agent, used:, ip: nil, owner: user)
    owner.sessions.create!(user_agent: agent, ip_address: ip, created_at: used, updated_at: used)
  end

  before do
    travel_to(Time.zone.local(2026, 12, 17, 10, 0))
    sign_in_as(user)
    Current.session.update!(user_agent: mac, ip_address: "85.254.12.34")
  end

  it "lists the user's own sign-ins, this device first and the others by their last use", :aggregate_failures do
    iphone_sign_in = signed_in_on(iphone, used: Time.zone.local(2026, 12, 2, 18, 5), ip: "212.3.192.40")
    phone = signed_in_on(samsung, used: Time.zone.local(2026, 12, 17, 8, 55), ip: "46.109.33.7")
    signed_in_on(samsung, used: 1.minute.ago, owner: create(:user))
    get profile_path

    expect(devices.at_css("h2").text).to eq("Your devices")
    expect(rows).to eq([
      [ "Chrome on macOS", "This device, 85.254.12.34, in use now", nil ],
      [ "Samsung Internet on Android", "46.109.33.7, last used 17.12.2026 08:55",
        [ "Sign out of Samsung Internet on Android", profile_device_path(phone) ] ],
      [ "Safari on iOS", "212.3.192.40, last used 02.12.2026 18:05",
        [ "Sign out of Safari on iOS", profile_device_path(iphone_sign_in) ] ]
    ])
  end

  it "shows a phone by the icon of a phone and a computer by that of a computer, and leaves out an address not known",
     :aggregate_failures do
    signed_in_on(samsung, used: 1.hour.ago)
    signed_in_on(nil, used: 2.hours.ago)
    get profile_path

    icons = devices.css("li").map { |row| IconsHelper::OUTLINES.key(row.at_css("svg path")[:d]) }
    expect(icons.zip(rows.map(&:second))).to eq([
      [ "computer-desktop", "This device, 85.254.12.34, in use now" ],
      [ "device-phone-mobile", "last used 17.12.2026 09:00" ],
      [ "computer-desktop", "last used 17.12.2026 08:00" ]
    ])
    expect(rows.last.first).to eq("Unknown browser on an unknown system")
  end

  it "shows only this device, without a button, when the user is signed in nowhere else" do
    get profile_path

    expect(rows).to eq([ [ "Chrome on macOS", "This device, 85.254.12.34, in use now", nil ] ])
  end

  it "signs out of another device at once and says which", :aggregate_failures do
    phone = signed_in_on(samsung, used: 1.hour.ago, ip: "46.109.33.7")
    delete profile_device_path(phone)

    expect(response).to have_http_status(:see_other)
    expect([ response.location, flash[:notice] ]).to eq([ profile_url, "Signed out of Samsung Internet on Android" ])
    expect(Session.exists?(phone.id)).to be(false)
    follow_redirect!
    expect(rows.map(&:first)).to eq([ "Chrome on macOS" ])
  end

  it "changes nothing for the sign-in on this device, one of another user or one already gone, and says it is gone",
     :aggregate_failures do
    another = signed_in_on(samsung, used: 1.hour.ago, owner: create(:user))
    gone = signed_in_on(iphone, used: 1.hour.ago).tap(&:destroy).id

    [ Current.session.id, another.id, gone ].each do |id|
      delete profile_device_path(id)

      expect([ response.location, flash[:notice] ]).to eq([ profile_url, "The device is already signed out" ])
    end
    expect(Session.where(id: [ Current.session.id, another.id ]).count).to eq(2)
  end

  it "refreshes the time of the last use of this device at most once an hour", :aggregate_failures do
    Current.session.update!(updated_at: 59.minutes.ago)
    get profile_path
    expect(Current.session.reload.updated_at).to eq(59.minutes.ago)

    travel 2.minutes
    get profile_path
    expect(Current.session.reload.updated_at).to eq(Time.current)
  end

  context "when signed in as a crew" do
    let(:user) { create(:user, :crew) }

    it "lists the crew's devices and signs out of its phone, whose notices stop", :aggregate_failures do
      subscription = create(:push_subscription, user:, session: signed_in_on(samsung, used: 1.hour.ago))
      get profile_path
      expect(rows.map(&:first)).to eq([ "Chrome on macOS", "Samsung Internet on Android" ])

      delete profile_device_path(subscription.session_id)
      expect([ response.location, flash[:notice] ]).to eq([ profile_url, "Signed out of Samsung Internet on Android" ])
      expect(PushSubscription.exists?(subscription.id)).to be(false)
    end
  end

  it "is not for a visitor without a sign-in" do
    phone = signed_in_on(samsung, used: 1.hour.ago)
    cookies.delete("session_id")
    delete profile_device_path(phone)

    expect([ response.location, Session.exists?(phone.id) ]).to eq([ new_session_url, true ])
  end
end
