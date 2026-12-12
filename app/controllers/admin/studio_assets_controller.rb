module Admin
  class StudioAssetsController < BaseController
    before_action { raise Pundit::NotAuthorizedError unless current_user.super_admin? }

    def create
      asset = StudioAsset.new(author: current_user)
      StudioAsset.transaction do
        SafeImage.attach!(asset.image, params[:image], preserve_transparency: true)
        asset.save!
        AuditLog.create!(actor: current_user, target: asset, action: "studio_asset.created", reason: "Import d’une image dans le Studio")
      end
      render json: { value: "asset:#{asset.id}", url: media_path(asset.image.attachment), label: "Image importée ##{asset.id}" }, status: :created
    rescue Exchanges::Invalid, ActiveRecord::RecordInvalid => error
      render json: { error: error.message }, status: :unprocessable_content
    end
  end
end
