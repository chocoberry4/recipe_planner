# A single "what I just did" log line. Stamped with the current time when
# submitted, and editable afterwards.
class SourdoughEntry < ApplicationRecord
  belongs_to :sourdough_session

  before_validation do
    self.note = note.to_s.strip.presence
    self.logged_at ||= Time.current
  end

  validates :note, presence: true, length: { maximum: 5000 }
end
