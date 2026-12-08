# A call made by the client by phone (2.6).
class ClientCall < Call
  include PhoneNumber

  # HND-03: a call taken from a partner has a caller only when its rules give one.
  validates :caller_name, presence: true, length: { in: 2..100 }, unless: -> { from_partner? && caller_name.blank? }
  phone_number :caller_phone, unless: -> { from_partner? && caller_phone.blank? }

  # BR-2: a client call starts as normal; the dispatcher may change it.
  before_validation { self.priority = "normal" if priority.blank? }

  def summary = I18n.t("models.client_call.summary")

  def detail = [ caller_name, caller_phone ].compact_blank.join(", ").presence
end
