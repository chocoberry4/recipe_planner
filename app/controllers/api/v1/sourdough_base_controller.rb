module Api
  module V1
    # Shared by every sourdough journal endpoint: logged in, the feature
    # switched on in Settings (404 otherwise, as with Tandoor import), and
    # records only ever reached through current_user.
    class SourdoughBaseController < Api::BaseController
      before_action :require_login
      before_action :require_sourdough_journal_enabled

      private

      # require_login has already rendered when there's no user, which halts
      # the chain before this runs.
      def require_sourdough_journal_enabled
        return if current_user.sourdough_journal_enabled?

        render json: { errors: [ "The sourdough journal is not enabled" ] }, status: :not_found
      end

      def find_session(id)
        current_user.sourdough_sessions.find(id)
      end

      # Every write returns the whole session, so the client just replaces
      # its copy rather than patching nested lists itself.
      def render_session(session_record, status: :ok)
        reloaded = current_user.sourdough_sessions
                               .includes(SourdoughSessionSerializer::EAGER_LOAD)
                               .find(session_record.id)
        render json: reloaded, serializer: SourdoughSessionSerializer, status: status
      end

      # nil when the upload is acceptable, otherwise why it isn't.
      def image_problem(file)
        return "No image file was uploaded" if file.blank? || !file.respond_to?(:content_type)
        return "Image must be a JPEG, PNG, WEBP, or GIF" unless Recipe::ALLOWED_IMAGE_CONTENT_TYPES.include?(file.content_type)

        "Image must be smaller than 15MB" if file.size > SourdoughPhoto::MAX_IMAGE_BYTES
      end

      def render_errors(record)
        render_messages(record.errors.full_messages)
      end

      def render_messages(messages)
        render json: { errors: messages }, status: :unprocessable_entity
      end
    end
  end
end
