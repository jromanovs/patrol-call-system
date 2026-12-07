FactoryBot.define do
  factory :guarded_site do
    # Far from the seeded C-00011 … C-00014: a test database made by
    # db:prepare holds the seeds.
    # The examples name sites of their own in the range of 90 000; the factory
    # counts from 70 001, so that neither meets the other in a run (#244).
    sequence(:contract_number, 70_001) { |n| format("C-%05d", n) }
    # #167: eight figures, the default format, far from the seeded sites.
    sequence(:number, 70_001) { |n| format("%08d", n) }
    name { "Warehouse No. 3" }
    client_name { "Example Trade Ltd" }
    address
    site_type { :warehouse }
    district { :north }
    keyholder_phone { "+37100000001" }
    contract_start_date { Date.new(2026, 3, 1) }

    trait :suspended do
      contract_status { :suspended }
    end
  end
end
