# EXP-01: the call-outs of partners are the staff's, as the calls are (BR-14).
class HandoverPolicy < ApplicationPolicy
  def index? = staff?
end
