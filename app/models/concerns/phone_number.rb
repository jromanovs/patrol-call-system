# 2.2, 2.6: a phone is kept as + and 8 to 15 digits. It is written down as
# it is dictated, in groups; the spaces, hyphens and brackets between them
# are left out before it is judged (#194). The browser leaves out the same
# ones (field_fault.js), so that both judge a value alike.
module PhoneNumber
  extend ActiveSupport::Concern

  SEPARATORS = /[\t\n\v\f\r \u00A0()-]/

  class_methods do
    def phone_number(attribute, **options)
      normalizes attribute, with: ->(phone) { phone.strip.gsub(SEPARATORS, "") }
      validates attribute, format: { with: /\A\+\d{8,15}\z/, message: :phone }, **options
    end
  end
end
