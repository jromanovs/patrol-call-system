# PRT-01: partners and the rules of the exchange are the administrator's (BR-14).
class PartnerPolicy < ApplicationPolicy
  %i[ index? create? update? destroy? key? ].each do |action|
    define_method(action) { user&.administrator? || false }
  end
end
