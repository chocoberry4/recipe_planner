# One optional photo, shared by a sourdough session and its log entries.
module SourdoughPhoto
  extend ActiveSupport::Concern

  # Larger than a recipe image's cap: these come straight off a phone camera.
  # The frontend downscales before uploading, so this is only a backstop.
  MAX_IMAGE_BYTES = 15.megabytes

  included do
    has_one_attached :image
  end

  def large_variant
    image.variant(resize_to_limit: [ 1600, 1600 ], format: :jpeg, saver: { quality: 85 })
  end
end
