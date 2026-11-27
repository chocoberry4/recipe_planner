require "rails_helper"

RSpec.describe "Sourdough journal", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  def log_in_as(user)
    post "/api/v1/login", params: { user: { email: user.email, password: "password123" } }
  end

  let(:user) { create(:user, sourdough_journal_enabled: true) }
  let(:record) { create(:sourdough_session, user: user) }
  let(:base) { "/api/v1/sourdough_sessions" }

  describe "access" do
    it "requires login" do
      get base

      expect(response).to have_http_status(:unauthorized)
    end

    it "404s when the feature is switched off" do
      log_in_as(create(:user))

      post base

      expect(response).to have_http_status(:not_found)
      expect(SourdoughSession.count).to eq(0)
    end

    it "can be switched on from user preferences" do
      off = create(:user)
      log_in_as(off)

      patch "/api/v1/user_preferences", params: { sourdough_journal_enabled: true }

      expect(response.parsed_body["sourdough_journal_enabled"]).to be(true)
      get base
      expect(response).to have_http_status(:ok)
    end

    it "never exposes another user's session or its contents" do
      other = create(:sourdough_session)
      entry = create(:sourdough_entry, sourdough_session: other)
      log_in_as(user)

      get base
      expect(response.parsed_body).to eq([])
      get "#{base}/#{other.id}"
      expect(response).to have_http_status(:not_found)
      patch "#{base}/#{other.id}", params: { sourdough_session: { title: "mine now" } }
      expect(response).to have_http_status(:not_found)
      post "#{base}/#{other.id}/entries", params: { sourdough_entry: { note: "hi" } }
      expect(response).to have_http_status(:not_found)
      post "#{base}/#{other.id}/ingredients", params: { sourdough_ingredient: { name: "salt" } }
      expect(response).to have_http_status(:not_found)
      delete "#{base}/#{record.id}/entries/#{entry.id}"
      expect(response).to have_http_status(:not_found)
      delete "#{base}/#{other.id}"
      expect(response).to have_http_status(:not_found)

      expect(other.reload.title).to be_nil
      expect(other.entries.count).to eq(1)
    end
  end

  describe "sessions" do
    before { log_in_as(user) }

    it "starts a session stamped with the current time" do
      freeze_time do
        post base

        expect(response).to have_http_status(:created)
        created = user.sourdough_sessions.last
        expect(created.started_at).to be_within(1.second).of(Time.current)
        expect(created.ended_at).to be_nil
      end
    end

    it "lists newest first" do
      older = create(:sourdough_session, user: user, started_at: 3.days.ago)
      newer = create(:sourdough_session, user: user, started_at: 1.day.ago)

      get base

      expect(response.parsed_body.map { |s| s["id"] }).to eq([ newer.id, older.id ])
    end

    it "edits times, ends, adds final notes and reopens" do
      patch "#{base}/#{record.id}", params: { sourdough_session: {
        started_at: "2026-11-20T08:00:00Z", ended_at: "2026-11-22T10:30:00Z", final_notes: "Open crumb"
      } }, as: :json

      expect(record.reload.started_at).to eq(Time.utc(2026, 11, 20, 8))
      expect(record.ended_at).to eq(Time.utc(2026, 11, 22, 10, 30))
      expect(record.final_notes).to eq("Open crumb")

      patch "#{base}/#{record.id}", params: { sourdough_session: { ended_at: nil } }, as: :json
      expect(record.reload.ended_at).to be_nil
    end

    it "rates a session out of 5 and clears the rating" do
      patch "#{base}/#{record.id}", params: { sourdough_session: { rating: 4 } }, as: :json
      expect(response.parsed_body["rating"]).to eq(4)

      patch "#{base}/#{record.id}", params: { sourdough_session: { rating: nil } }, as: :json
      expect(response).to have_http_status(:ok)
      expect(record.reload.rating).to be_nil
    end

    it "rejects a rating that isn't a whole number from 1 to 5" do
      [ 0, 6, 2.5, "great" ].each do |rating|
        patch "#{base}/#{record.id}", params: { sourdough_session: { rating: rating } }, as: :json

        expect(response).to have_http_status(:unprocessable_entity)
      end
      expect(record.reload.rating).to be_nil
    end

    it "rejects an end before the start" do
      patch "#{base}/#{record.id}", params: { sourdough_session: { ended_at: record.started_at - 1.hour } }, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(record.reload.ended_at).to be_nil
    end

    it "keeps the start time if sent blank" do
      original = record.started_at

      patch "#{base}/#{record.id}", params: { sourdough_session: { started_at: "" } }, as: :json

      expect(record.reload.started_at).to be_within(1.second).of(original)
    end

    it "deletes a session with its entries and ingredients" do
      create(:sourdough_entry, sourdough_session: record)
      create(:sourdough_ingredient, sourdough_session: record)

      delete "#{base}/#{record.id}"

      expect(response).to have_http_status(:no_content)
      expect([ SourdoughSession.count, SourdoughEntry.count, SourdoughIngredient.count ]).to eq([ 0, 0, 0 ])
    end
  end

  describe "log entries" do
    before { log_in_as(user) }

    it "timestamps a new entry on submit" do
      freeze_time do
        post "#{base}/#{record.id}/entries", params: { sourdough_entry: { note: "Mixed the dough" } }

        expect(response).to have_http_status(:created)
        expect(record.entries.last.logged_at).to be_within(1.second).of(Time.current)
      end
    end

    it "lets the timestamp be edited and returns entries in time order" do
      first = create(:sourdough_entry, sourdough_session: record, note: "a", logged_at: 2.hours.ago)
      second = create(:sourdough_entry, sourdough_session: record, note: "b", logged_at: 1.hour.ago)

      patch "#{base}/#{record.id}/entries/#{second.id}",
            params: { sourdough_entry: { logged_at: 3.hours.ago.iso8601 } }

      expect(response.parsed_body["entries"].map { |e| e["id"] }).to eq([ second.id, first.id ])
    end

    it "rejects a blank note" do
      post "#{base}/#{record.id}/entries", params: { sourdough_entry: { note: "  " } }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(record.entries.count).to eq(0)
    end

    it "deletes an entry" do
      entry = create(:sourdough_entry, sourdough_session: record)

      delete "#{base}/#{record.id}/entries/#{entry.id}"

      expect(response.parsed_body["entries"]).to eq([])
    end
  end

  describe "log entry photos" do
    before { log_in_as(user) }

    def photo(content_type = "image/jpeg")
      Rack::Test::UploadedFile.new(StringIO.new("fake"), content_type, original_filename: "dough.jpg")
    end

    def entry_with_photo(note: "Shaped")
      post "#{base}/#{record.id}/entries", params: { sourdough_entry: { note: note, image: photo } }
      record.entries.last
    end

    it "saves text and a photo together" do
      entry = entry_with_photo

      expect(response).to have_http_status(:created)
      expect(entry.image).to be_attached
      expect(response.parsed_body["entries"].first["image_url"]).to include("/rails/active_storage/")
    end

    it "accepts a photo with no text" do
      entry = entry_with_photo(note: "")

      expect(response).to have_http_status(:created)
      expect(entry.note).to eq("")
    end

    it "saves nothing when the file isn't an image" do
      post "#{base}/#{record.id}/entries", params: { sourdough_entry: { note: "hi", image: photo("text/plain") } }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(record.entries.count).to eq(0)
    end

    it "won't treat a string as a reference to a stored file" do
      blob = ActiveStorage::Blob.create_and_upload!(io: StringIO.new("x"), filename: "other.jpg")

      post "#{base}/#{record.id}/entries", params: { sourdough_entry: { note: "hi", image: blob.signed_id } }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(record.entries.count).to eq(0)
    end

    it "adds, keeps and removes the photo on an existing entry" do
      entry = create(:sourdough_entry, sourdough_session: record)
      path = "#{base}/#{record.id}/entries/#{entry.id}"

      patch path, params: { sourdough_entry: { image: photo } }
      expect(entry.reload.image).to be_attached

      patch path, params: { sourdough_entry: { note: "Edited" } }
      expect(entry.reload.image).to be_attached

      patch path, params: { sourdough_entry: { remove_image: true } }
      expect(response).to have_http_status(:ok)
      expect(entry.reload.image).not_to be_attached
      expect(entry.note).to eq("Edited")
    end

    it "keeps the photo if removing it would leave the entry empty" do
      entry = entry_with_photo(note: "")

      patch "#{base}/#{record.id}/entries/#{entry.id}", params: { sourdough_entry: { remove_image: true } }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(entry.reload.image).to be_attached
    end
  end

  describe "ingredients" do
    before { log_in_as(user) }

    it "adds, edits and removes" do
      post "#{base}/#{record.id}/ingredients",
           params: { sourdough_ingredient: { name: "water", quantity: "350", unit: "g" } }
      ingredient = record.ingredients.last
      expect([ ingredient.name, ingredient.quantity.to_f, ingredient.unit ]).to eq([ "water", 350.0, "g" ])

      patch "#{base}/#{record.id}/ingredients/#{ingredient.id}", params: { sourdough_ingredient: { quantity: "375" } }
      expect(ingredient.reload.quantity.to_f).to eq(375.0)

      delete "#{base}/#{record.id}/ingredients/#{ingredient.id}"
      expect(record.ingredients.count).to eq(0)
    end

    it "rejects a blank name or a negative quantity" do
      post "#{base}/#{record.id}/ingredients", params: { sourdough_ingredient: { name: "" } }
      expect(response).to have_http_status(:unprocessable_entity)
      post "#{base}/#{record.id}/ingredients", params: { sourdough_ingredient: { name: "salt", quantity: "-1" } }
      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  describe "photo" do
    before { log_in_as(user) }

    def upload(content_type)
      file = Rack::Test::UploadedFile.new(StringIO.new("fake"), content_type, original_filename: "dough.jpg")
      post "#{base}/#{record.id}/image", params: { image: file }
    end

    it "attaches and removes a photo" do
      upload("image/jpeg")

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body["image_url"]).to include("/rails/active_storage/")

      delete "#{base}/#{record.id}/image"
      expect(response.parsed_body["image_url"]).to be_nil
    end

    it "rejects a non-image" do
      upload("text/plain")

      expect(response).to have_http_status(:unprocessable_entity)
      expect(record.reload.image).not_to be_attached
    end
  end
end
