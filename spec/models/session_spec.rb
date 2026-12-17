require "rails_helper"

RSpec.describe Session do
  include_context "without the seeded records"

  # #322: the browser and the system a session was signed in from, as their
  # user agents name them, for the list of the user's devices.
  describe "the browser and the system" do
    {
      "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 " \
      "Safari/537.36" => %w[ chrome macos ],
      "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 " \
      "Safari/537.36 Edg/131.0.0.0" => %w[ edge windows ],
      "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 " \
      "Safari/537.36 OPR/115.0.0.0" => %w[ opera windows ],
      "Mozilla/5.0 (X11; Linux x86_64; rv:133.0) Gecko/20100101 Firefox/133.0" => %w[ firefox linux ],
      "Mozilla/5.0 (X11; CrOS x86_64 14541.0.0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 " \
      "Safari/537.36" => %w[ chrome chromeos ],
      "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) " \
      "Version/18.1 Mobile/15E148 Safari/604.1" => %w[ safari ios ],
      "Mozilla/5.0 (iPad; CPU OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) CriOS/131.0.6778.73 " \
      "Mobile/15E148 Safari/604.1" => %w[ chrome ios ],
      "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) FxiOS/133.0 " \
      "Mobile/15E148 Safari/605.1.15" => %w[ firefox ios ],
      "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) " \
      "Version/18.0 EdgiOS/131.2903.68 Mobile/15E148 Safari/605.1.15" => %w[ edge ios ],
      "Mozilla/5.0 (Linux; Android 14; SM-S921B) AppleWebKit/537.36 (KHTML, like Gecko) SamsungBrowser/26.0 " \
      "Chrome/122.0.0.0 Mobile Safari/537.36" => %w[ samsung android ],
      "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile " \
      "Safari/537.36 EdgA/131.0.0.0" => %w[ edge android ],
      "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile " \
      "Safari/537.36" => %w[ chrome android ],
      "Mozilla/5.0 (Android 14; Mobile; rv:133.0) Gecko/133.0 Firefox/133.0" => %w[ firefox android ],
      "curl/8.7.1" => %w[ unknown unknown ],
      "" => %w[ unknown unknown ],
      nil => %w[ unknown unknown ]
    }.each do |agent, (browser, system)|
      it "names #{browser} on #{system} for #{agent.inspect[0, 60]}" do
        session = described_class.new(user_agent: agent)

        expect([ session.browser, session.operating_system ]).to eq([ browser, system ])
      end
    end

    it "takes a session on Android or iOS for one on a phone, on any other system for one on a computer" do
      agents = { "android" => "Mozilla/5.0 (Linux; Android 10; K) Chrome/131.0.0.0 Mobile Safari/537.36",
                 "ios" => "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) Mobile/15E148 Safari/604.1",
                 "macos" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) Safari/605.1.15", "unknown" => nil }

      expect(agents.transform_values { |agent| described_class.new(user_agent: agent).phone? })
        .to eq("android" => true, "ios" => true, "macos" => false, "unknown" => false)
    end
  end

  # #322: the last use, shown in the list of the user's devices.
  describe "the last use" do
    let(:user) { create(:user) }

    it "is refreshed at most once an hour", :aggregate_failures do
      session = travel_to(Time.zone.local(2026, 12, 17, 8, 0)) { user.sessions.create! }

      travel_to(Time.zone.local(2026, 12, 17, 8, 59)) { session.mark_used }
      expect(session.reload.updated_at).to eq(Time.zone.local(2026, 12, 17, 8, 0))

      travel_to(Time.zone.local(2026, 12, 17, 9, 0, 1)) { session.mark_used }
      expect(session.reload.updated_at).to eq(Time.zone.local(2026, 12, 17, 9, 0, 1))
    end
  end
end
