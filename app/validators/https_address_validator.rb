# EVT-01, PRT-02: the address of another installation or program: https and a
# host, up to 500 characters; on a local installation also http of this
# computer, for the test programs.
class HttpsAddressValidator < ActiveModel::EachValidator
  LOCAL = %w[ 127.0.0.1 localhost ::1 ].freeze

  def validate_each(record, attribute, value)
    address = URI.parse(value.to_s)
    local = Rails.env.local? && address.scheme == "http" && address.hostname.in?(LOCAL)
    return if value.to_s.length <= 500 && address.hostname.present? && (address.scheme == "https" || local)

    record.errors.add(attribute, :address)
  rescue URI::InvalidURIError
    record.errors.add(attribute, :address)
  end
end
