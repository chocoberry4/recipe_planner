module Api
  module V1
    # The photo of the finished dough. One per session; uploading again
    # replaces it.
    class SourdoughImagesController < SourdoughBaseController
      before_action { @record = find_session(params[:sourdough_session_id]) }

      def create
        file = params[:image]

        return render_messages([ "No image file was uploaded" ]) if file.blank? || !file.respond_to?(:content_type)

        unless Recipe::ALLOWED_IMAGE_CONTENT_TYPES.include?(file.content_type)
          return render_messages([ "Image must be a JPEG, PNG, WEBP, or GIF" ])
        end
        return render_messages([ "Image must be smaller than 15MB" ]) if file.size > SourdoughSession::MAX_IMAGE_BYTES

        @record.image.attach(file)
        render_session(@record)
      end

      def destroy
        @record.image.purge if @record.image.attached?
        render_session(@record)
      end
    end
  end
end
