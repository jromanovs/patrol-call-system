# EXT-01: external systems and their keys are the administrator's (BR-14).
class ExternalSystemPolicy < ApplicationPolicy
  %i[ index? create? update? destroy? key? ].each do |action|
    define_method(action) { user&.administrator? || false }
  end
end
