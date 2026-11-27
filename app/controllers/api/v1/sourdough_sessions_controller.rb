module Api
  module V1
    class SourdoughSessionsController < SourdoughBaseController
      def index
        sessions = current_user.sourdough_sessions
                               .includes(SourdoughSessionSerializer::EAGER_LOAD)
                               .order(started_at: :desc, id: :desc)
        render json: sessions, each_serializer: SourdoughSessionSerializer
      end

      def show
        render_session(find_session(params[:id]))
      end

      # An empty request body is the normal case: "start a session now".
      def create
        record = current_user.sourdough_sessions.build(params.fetch(:sourdough_session, {}).permit(:title))
        record.save ? render_session(record, status: :created) : render_errors(record)
      end

      # Sending `ended_at: null` reopens a session and `rating: null` clears the
      # rating; started_at can't be blanked.
      def update
        record = find_session(params[:id])
        attributes = params.require(:sourdough_session).permit(:title, :started_at, :ended_at, :final_notes, :rating)
        attributes.delete(:started_at) if attributes.key?(:started_at) && attributes[:started_at].blank?

        record.update(attributes) ? render_session(record) : render_errors(record)
      end

      def destroy
        find_session(params[:id]).destroy
        head :no_content
      end
    end
  end
end
