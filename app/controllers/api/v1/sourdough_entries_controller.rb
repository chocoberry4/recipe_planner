module Api
  module V1
    class SourdoughEntriesController < SourdoughBaseController
      before_action { @record = find_session(params[:sourdough_session_id]) }

      def create
        entry = @record.entries.build(entry_params)
        entry.save ? render_session(@record, status: :created) : render_errors(entry)
      end

      def update
        entry = @record.entries.find(params[:id])
        attributes = entry_params
        attributes.delete(:logged_at) if attributes.key?(:logged_at) && attributes[:logged_at].blank?

        entry.update(attributes) ? render_session(@record) : render_errors(entry)
      end

      def destroy
        @record.entries.find(params[:id]).destroy
        render_session(@record)
      end

      private

      def entry_params
        params.require(:sourdough_entry).permit(:note, :logged_at)
      end
    end
  end
end
