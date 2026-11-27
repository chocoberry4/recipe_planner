module Api
  module V1
    class SourdoughSessionSerializer < ActiveModel::Serializer
      EAGER_LOAD = { entries: { image_attachment: :blob }, ingredients: {}, image_attachment: :blob }.freeze

      attributes :id, :title, :started_at, :ended_at, :final_notes, :rating, :image_url, :entries, :ingredients

      def image_url
        photo_url(object)
      end

      def entries
        object.entries.sort_by { |e| [ e.logged_at, e.id ] }.map do |entry|
          { id: entry.id, note: entry.note, logged_at: entry.logged_at, image_url: photo_url(entry) }
        end
      end

      def ingredients
        object.ingredients.sort_by(&:id).map do |ingredient|
          { id: ingredient.id, name: ingredient.name, quantity: ingredient.quantity&.to_f, unit: ingredient.unit }
        end
      end

      private

      def photo_url(record)
        return nil unless record.image.attached?

        Rails.application.routes.url_helpers.rails_storage_proxy_path(record.large_variant, only_path: true)
      end
    end
  end
end
