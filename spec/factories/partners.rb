FactoryBot.define do
  # PRT-01: another security company in an installation of its own.
  factory :partner do
    sequence(:name) { |number| "Demo Security #{number}" }
    sequence(:registration_number) { |number| (40_000_000_000 + number).to_s }
    base_url { "https://two.example.test" }

    # PRT-05: the key and the secret its installation issued for us.
    trait :ready do
      outbound_key_given { "pcs_#{SecureRandom.base58(40)}" }
      outbound_secret_given { "whsec_#{Base64.strict_encode64(SecureRandom.bytes(32))}" }
    end
  end

  # PRT-07: a site on the list given to a partner.
  factory :site_share do
    guarded_site
    partner { association :partner, cooperation: :site_list }
  end

  # PRT-07: a site a partner gave.
  factory :partner_site do
    partner
    sequence(:site_ref) { |number| "S-#{number}" }
    address_text { "Tērbatas iela 14, Rīga, LV-1011" }
    latitude { 56.9561 }
    longitude { 24.1235 }
    received_at { Time.current }
  end
end

FactoryBot.define do
  # HND-01: a call handed over to a partner.
  factory :handover do
    call factory: :alarm_call
    partner
    direction { :sent }
    offered_at { Time.current }
  end
end
