module Api
  module V1
    class SourdoughSessionSerializer < ActiveModel::Serializer
      EAGER_LOAD = { entries: {}, ingredients: {}, image_attachment: :blob }.freeze

      attributes :id, :title, :started_at, :ended_at, :final_notes, :image_url, :entries, :ingredients

      def image_url
        return nil unless object.image.attached?

        Rails.application.routes.url_helpers.rails_storage_proxy_path(object.large_variant, only_path: true)
      end

      def entries
        object.entries.sort_by { |e| [ e.logged_at, e.id ] }.map do |entry|
          { id: entry.id, note: entry.note, logged_at: entry.logged_at }
        end
      end

      def ingredients
        object.ingredients.sort_by(&:id).map do |ingredient|
          { id: ingredient.id, name: ingredient.name, quantity: ingredient.quantity&.to_f, unit: ingredient.unit }
        end
      end
    end
  end
end
