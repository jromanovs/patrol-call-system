require "rails_helper"

RSpec.describe Webhook do
  # EVT-02: the example of the specification of Standard Webhooks.
  it "signs as Standard Webhooks does" do
    signature = described_class.signature("whsec_MfKQ9r8GKYqrTwjUPD8ILPZIo2LaLaSw", "msg_p5jXN8AQM9LWM0D4loKWxJek", 1_614_265_330,
                                          '{"test": 2432232314}')

    expect(signature).to eq("v1,g0hM9SsE+OTPJTGt/tmIKtSyZlE3uFJELVlNIOLJ1OE=")
  end

  it "gives the three headers of a message", :aggregate_failures do
    headers = described_class.headers("whsec_MfKQ9r8GKYqrTwjUPD8ILPZIo2LaLaSw", "msg_p5jXN8AQM9LWM0D4loKWxJek",
                                      Time.zone.at(1_614_265_330), '{"test": 2432232314}')

    expect(headers).to eq("Content-Type" => "application/json", "webhook-id" => "msg_p5jXN8AQM9LWM0D4loKWxJek",
                          "webhook-timestamp" => "1614265330",
                          "webhook-signature" => "v1,g0hM9SsE+OTPJTGt/tmIKtSyZlE3uFJELVlNIOLJ1OE=")
  end

  it "answers nil when nobody answers at the address" do
    port = TCPServer.open("127.0.0.1", 0) { |server| server.addr[1] }

    expect(described_class.post("http://127.0.0.1:#{port}/events", {}, "{}")).to be_nil
  end
end
