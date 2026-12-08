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

FactoryBot.define do
  # EVT-01: an event kept for an external system.
  factory :outbound_event do
    external_system
    kind { "call.created" }
    body { { "call" => { "id" => 1, "external_id" => "A-1" } } }
  end

  # EVT-06: one request of the exchange.
  factory :exchange_record do
    external_system
    direction { :received }
    kind { "POST /api/v1/calls" }
    status { 201 }
    at { Time.current }
  end
end
