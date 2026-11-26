module Api
  module V1
    class SourdoughEntriesController < SourdoughBaseController
      before_action { @record = find_session(params[:sourdough_session_id]) }

      def create
        save_entry(@record.entries.build, entry_params, status: :created)
      end

      # `image` replaces the entry's photo; `remove_image` takes it away.
      def update
        entry = @record.entries.find(params[:id])
        attributes = entry_params
        attributes.delete(:logged_at) if attributes.key?(:logged_at) && attributes[:logged_at].blank?

        save_entry(entry, attributes)
      end

      def destroy
        @record.entries.find(params[:id]).destroy
        render_session(@record)
      end

      private

      # Text and photo are saved together, so a rejected photo saves nothing.
      def save_entry(entry, attributes, status: :ok)
        photo = attributes.delete(:image)
        remove = ActiveModel::Type::Boolean.new.cast(attributes.delete(:remove_image))

        if photo.present?
          # Checked here so that only a real upload is ever assigned: a string
          # would be read as a reference to an already stored file.
          problem = image_problem(photo)
          return render_messages([ problem ]) if problem

          attributes[:image] = photo
        elsif remove
          attributes[:image] = nil
        end

        entry.assign_attributes(attributes)
        entry.save ? render_session(@record, status: status) : render_errors(entry)
      end

      def entry_params
        params.require(:sourdough_entry).permit(:note, :logged_at, :image, :remove_image)
      end
    end
  end
end
