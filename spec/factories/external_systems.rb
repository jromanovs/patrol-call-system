FactoryBot.define do
  factory :external_system do
    sequence(:name) { |number| "Monitoring software #{number}" }
  end

  # EXT-02: a call the key of an external system registered; nobody of the
  # staff registered it.
  trait :from_system do
    registered_by { nil }
    origin { :system }
    external_system
    sequence(:external_id) { |number| "A-2026-#{number.to_s.rjust(6, '0')}" }
  end
end
