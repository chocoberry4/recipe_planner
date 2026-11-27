class AddRatingToSourdoughSessions < ActiveRecord::Migration[8.0]
  def change
    add_column :sourdough_sessions, :rating, :integer
  end
end
