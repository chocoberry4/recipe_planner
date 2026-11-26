# One dated and timed bake: ingredients, a timestamped log of what was done,
# and a closing note (plus optional photo) on how the dough turned out.
# `ended_at` nil means the session is still in progress. A session can run
# over several days, and the planner shows it on each of them.
class SourdoughSession < ApplicationRecord
  belongs_to :user
  has_many :entries, class_name: "SourdoughEntry", dependent: :destroy
  has_many :ingredients, class_name: "SourdoughIngredient", dependent: :destroy

  has_one_attached :image

  # Larger than a recipe image's cap: these come straight off a phone camera.
  # The frontend downscales before uploading, so this is only a backstop.
  MAX_IMAGE_BYTES = 15.megabytes

  before_validation do
    self.title = title.to_s.squish.presence
    self.final_notes = final_notes.to_s.strip.presence
    self.started_at ||= Time.current
  end

  validates :title, length: { maximum: 200 }
  validate :ends_after_it_starts

  def large_variant
    image.variant(resize_to_limit: [ 1600, 1600 ], format: :jpeg, saver: { quality: 85 })
  end

  private

  def ends_after_it_starts
    return unless ended_at && started_at && ended_at < started_at

    errors.add(:ended_at, "can't be before the start time")
  end
end
