class CreateSourdoughJournal < ActiveRecord::Migration[8.0]
  def change
    add_column :users, :sourdough_journal_enabled, :boolean, null: false, default: false

    create_table :sourdough_sessions do |t|
      t.references :user, null: false, foreign_key: true
      t.string :title
      t.datetime :started_at, null: false
      t.datetime :ended_at
      t.text :final_notes

      t.timestamps
    end

    create_table :sourdough_entries do |t|
      t.references :sourdough_session, null: false, foreign_key: true
      t.text :note, null: false
      t.datetime :logged_at, null: false

      t.timestamps
    end

    create_table :sourdough_ingredients do |t|
      t.references :sourdough_session, null: false, foreign_key: true
      t.string :name, null: false
      t.decimal :quantity
      t.string :unit

      t.timestamps
    end
  end
end
