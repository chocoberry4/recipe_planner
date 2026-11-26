FactoryBot.define do
  factory :sourdough_session do
    association :user, factory: %i[user], sourdough_journal_enabled: true
    started_at { Time.current }
  end

  factory :sourdough_entry do
    association :sourdough_session
    note { "Stretch and fold" }
    logged_at { Time.current }
  end

  factory :sourdough_ingredient do
    association :sourdough_session
    name { "strong white flour" }
    quantity { 500 }
    unit { "g" }
  end
end
