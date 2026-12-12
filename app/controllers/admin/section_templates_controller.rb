module Admin
  class SectionTemplatesController < BaseController
    before_action { raise Pundit::NotAuthorizedError unless current_user.super_admin? }
    before_action :find_template, only: %i[update destroy restore]
    rescue_from Exchanges::Invalid, ActiveRecord::RecordInvalid, ActiveRecord::StaleObjectError, ActiveRecord::RecordNotUnique, with: :template_error

    def index
      render json: { templates: StudioSectionTemplate.order(:name, :id).map(&:as_library_item) }
    end

    def create
      record = StudioSectionTemplate.new(template_params.except(:lock_version).merge(author: current_user))
      save_template(record, "created")
    end

    def update
      raise Exchanges::Invalid, "Restaurez ce modèle avant de le modifier." if @template.archived_at?
      @template.assign_attributes(template_params.except(:lock_version))
      save_template(@template, "updated")
    end

    def destroy
      @template.archived_at = Time.current
      save_template(@template, "archived")
    end

    def restore
      @template.archived_at = nil
      save_template(@template, "restored")
    end

    private

    def find_template
      @template = StudioSectionTemplate.find(params[:id])
      version = Integer(params[:lock_version] || params.dig(:section_template, :lock_version), exception: false)
      raise Exchanges::Invalid, "Ce modèle a changé. Rechargez la bibliothèque avant de recommencer." unless version == @template.lock_version
    end

    def template_params
      params.require(:section_template).permit(:name, :description, :feature, :lock_version, document: %i[version html css]).to_h
    end

    def save_template(record, action)
      StudioSectionTemplate.transaction do
        record.save!
        AuditLog.create!(actor: current_user, target: record, action: "studio_template.#{action}", reason: "Modèle de section : #{record.name}")
      end
      render json: { template: record.as_library_item }
    end

    def template_error(error)
      message = case error
      when ActiveRecord::RecordInvalid then error.record.errors.of_kind?(:name_key, :taken) ? "Un modèle porte déjà ce nom. Choisissez un autre nom." : error.record.errors.full_messages.join(". ")
      when ActiveRecord::RecordNotUnique then "Un modèle porte déjà ce nom. Choisissez un autre nom."
      when ActiveRecord::StaleObjectError then "Ce modèle a changé. Rechargez la bibliothèque avant de recommencer."
      else error.message
      end
      render json: { error: message }, status: :unprocessable_content
    end
  end
end
