class SourdoughIngredient < ApplicationRecord
  belongs_to :sourdough_session

  before_validation do
    self.name = name.to_s.squish
    self.unit = unit.to_s.strip.presence
  end

  validates :name, presence: true, length: { maximum: 200 }
  validates :quantity, numericality: { greater_than: 0 }, allow_nil: true
end
