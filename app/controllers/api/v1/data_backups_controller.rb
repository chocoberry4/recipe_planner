module Api
  module V1
    # GET downloads the current user's data as a .zip; POST restores one.
    class DataBackupsController < Api::BaseController
      before_action :require_login

      def show
        send_data UserDataExporter.call(current_user),
                  filename: "plate-it-backup-#{Date.current.iso8601}.zip",
                  type: "application/zip",
                  disposition: "attachment"
      end

      def create
        file = params[:file]
        unless file.respond_to?(:tempfile)
          return render json: { errors: [ "No file was uploaded" ] }, status: :unprocessable_entity
        end

        result = UserDataImporter.call(file.tempfile.path, user: current_user)
        render json: {
          imported: result.imported,
          skipped: result.skipped,
          errors: result.errors,
          user: user_json(current_user.reload)
        }
      rescue UserDataImporter::InvalidFile => e
        render json: { errors: [ e.message ] }, status: :unprocessable_entity
      end
    end
  end
end
