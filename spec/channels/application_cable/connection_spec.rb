require "rails_helper"

RSpec.describe ApplicationCable::Connection do
  let(:user) { create(:user) }

  # #322: the connection is known by the session of its browser, whose end
  # closes it.
  it "connects a signed-in user, known by the session" do
    session = user.sessions.create!
    cookies.signed[:session_id] = session.id
    connect "/cable"

    expect([ connection.current_session, connection.current_session.user ]).to eq([ session, user ])
  end

  # #322: a page open in the browser of an ended session receives nothing
  # more: its live connection is closed, and is refused when it tries again.
  describe "the end of its session (BR-13)" do
    let(:session) { user.sessions.create! }

    before do
      cookies.signed[:session_id] = session.id
      connect "/cable"
    end

    def closed = have_broadcasted_to("action_cable/#{connection.connection_identifier}").with(type: "disconnect", reconnect: false)

    it "closes the connection at the sign-out on its browser, as at the sign-out of it on another device" do
      expect { session.destroy }.to closed
    end

    it "closes the connection when the user is made inactive" do
      expect { user.update!(active: false) }.to closed
    end

    it "closes the connection when the password of the user changes" do
      expect { user.update!(password: "another-long-password") }.to closed
    end

    it "leaves the connection of another session of the user open" do
      other = user.sessions.create!

      expect { other.destroy }.not_to closed
    end
  end

  it "refuses a visitor without a session" do
    expect { connect "/cable" }.to have_rejected_connection
  end

  it "refuses the session of a user made inactive (BR-13)" do
    cookies.signed[:session_id] = user.sessions.create!.id
    user.update_column(:active, false)

    expect { connect "/cable" }.to have_rejected_connection
  end
end
