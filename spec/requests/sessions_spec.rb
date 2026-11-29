require "rails_helper"

RSpec.describe "Sessions" do
  let(:password) { "correct-horse-battery" }
  let(:user) { create(:user, password: password) }

  it "sends a visitor who is not signed in to the sign-in page" do
    get "/calls"

    expect(response).to redirect_to(new_session_path)
  end

  it "does not mark the system's name as the current page on the sign-in page" do
    get new_session_path

    expect(response.parsed_body.at_css("header a.brand")["aria-current"]).to be_nil
  end

  it "gives every field of the sign-in form a label and a hint" do
    get new_session_path

    expect(fields_without_label_or_hint(response.parsed_body)).to be_empty
  end

  it "signs a user in with the right password and opens the board", :aggregate_failures do
    post session_path, params: { email_address: user.email_address, password: password, altcha: altcha_payload }
    expect(response).to redirect_to(root_path)

    get root_path
    expect(response).to have_http_status(:ok)
  end

  it "refuses a wrong password with a message that does not say which part was wrong", :aggregate_failures do
    post session_path, params: { email_address: user.email_address, password: "wrong-password", altcha: altcha_payload }

    expect(response).to redirect_to(new_session_path)
    expect(flash[:alert]).to eq("Try another email address or password.")
  end

  it "refuses the sign-in without a solved check", :aggregate_failures do
    post session_path, params: { email_address: user.email_address, password: password }

    expect(response).to redirect_to(new_session_path)
    expect(flash[:alert]).to eq("Verification failed. Try again.")
  end

  it "refuses a solved check that was already used", :aggregate_failures do
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    payload = altcha_payload
    post session_path, params: { email_address: user.email_address, password: password, altcha: payload }
    delete session_path

    post session_path, params: { email_address: user.email_address, password: password, altcha: payload }
    expect(flash[:alert]).to eq("Verification failed. Try again.")
  end

  it "refuses an inactive user with the same message as a wrong password", :aggregate_failures do
    user.update!(active: false)
    post session_path, params: { email_address: user.email_address, password: password, altcha: altcha_payload }

    expect(response).to redirect_to(new_session_path)
    expect(flash[:alert]).to eq("Try another email address or password.")
  end

  it "remembers when the user signed in" do
    freeze_time do
      post session_path, params: { email_address: user.email_address, password: password, altcha: altcha_payload }

      expect(user.reload.last_signed_in_at).to eq(Time.current)
    end
  end

  it "stops accepting the session of a user made inactive" do
    sign_in_as(user)
    user.update_column(:active, false)

    get root_path
    expect(response).to redirect_to(new_session_path)
  end

  context "with the limit of attempts from one address (AUTH-03, BR-16)" do
    def attempt(with: "wrong-password")
      post session_path, params: { email_address: user.email_address, password: with, altcha: altcha_payload }
    end

    it "checks the 10th attempt within 3 minutes as usual and refuses the 11th", :aggregate_failures do
      10.times { attempt }
      expect(flash[:alert]).to eq("Try another email address or password.")

      attempt(with: password)
      expect(response).to redirect_to(new_session_path)
      expect(flash[:alert]).to eq("Try again later.")
    end

    it "checks an attempt again once the 3 minutes have passed" do
      11.times { attempt }
      travel 3.minutes + 1.second

      attempt(with: password)
      expect(response).to redirect_to(root_path)
    end
  end

  it "signs the user out", :aggregate_failures do
    sign_in_as(user)
    delete session_path
    expect(response).to redirect_to(new_session_path)

    get root_path
    expect(response).to redirect_to(new_session_path)
  end
end
