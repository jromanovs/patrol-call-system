require "net/http"

# EVT-02, EVT-03: a message to an external system, signed as Standard
# Webhooks describes: HMAC-SHA256 over the id, the time in seconds and the
# body, with the bytes the secret gives after "whsec_".
module Webhook
  # A recipient that has not answered by then has not taken the message.
  WAIT = 10

  module_function

  def signature(secret, id, timestamp, body)
    key = Base64.decode64(secret.delete_prefix("whsec_"))
    "v1,#{Base64.strict_encode64(OpenSSL::HMAC.digest('SHA256', key, "#{id}.#{timestamp}.#{body}"))}"
  end

  # PRT-05: a message to a partner carries also the key the partner gave.
  def headers(secret, id, time, body, key: nil)
    { "Content-Type" => "application/json", "webhook-id" => id, "webhook-timestamp" => time.to_i.to_s,
      "webhook-signature" => signature(secret, id, time.to_i, body), "Authorization" => ("Bearer #{key}" if key) }.compact
  end

  # The status of the answer, or nil when none came.
  def post(url, headers, body)
    uri = URI(url)
    Net::HTTP.start(uri.hostname, uri.port, use_ssl: uri.scheme == "https", open_timeout: WAIT, read_timeout: WAIT,
                                            write_timeout: WAIT) do |http|
      http.post(uri.request_uri, body, headers).code.to_i
    end
  rescue SystemCallError, IOError, SocketError, Timeout::Error, OpenSSL::SSL::SSLError, Net::ProtocolError
    nil
  end

  # HND-16: the status and the body of the answer, or nil when none came.
  def get(url, headers)
    uri = URI(url)
    Net::HTTP.start(uri.hostname, uri.port, use_ssl: uri.scheme == "https", open_timeout: WAIT, read_timeout: WAIT) do |http|
      answer = http.get(uri.request_uri, headers)
      [ answer.code.to_i, answer.body ]
    end
  rescue SystemCallError, IOError, SocketError, Timeout::Error, OpenSSL::SSL::SSLError, Net::ProtocolError
    nil
  end
end
