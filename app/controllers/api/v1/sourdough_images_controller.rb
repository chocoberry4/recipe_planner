module Api
  module V1
    # The photo of the finished dough. One per session; uploading again
    # replaces it.
    class SourdoughImagesController < SourdoughBaseController
      before_action { @record = find_session(params[:sourdough_session_id]) }

      def create
        problem = image_problem(params[:image])
        return render_messages([ problem ]) if problem

        @record.image.attach(params[:image])
        render_session(@record)
      end

      def destroy
        @record.image.purge if @record.image.attached?
        render_session(@record)
      end
    end
  end
end
