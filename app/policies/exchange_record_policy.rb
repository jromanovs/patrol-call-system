# EVT-06: the record of the exchange is the administrator's (BR-14).
class ExchangeRecordPolicy < ApplicationPolicy
  def index? = user&.administrator? || false
end
