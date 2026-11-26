# A single "what I just did" log line: text, a photo, or both. Stamped with the
# current time when submitted, and editable afterwards.
class SourdoughEntry < ApplicationRecord
  include SourdoughPhoto

  belongs_to :sourdough_session

  before_validation do
    # The column is NOT NULL, so a photo-only entry stores an empty note.
    self.note = note.to_s.strip
    self.logged_at ||= Time.current
  end

  validates :note, length: { maximum: 5000 }
  validate :has_text_or_photo

  private

  def has_text_or_photo
    errors.add(:base, "Add some text or a photo") if note.blank? && !image.attached?
  end
end
