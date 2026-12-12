module Admin
  class ConversationsController < BaseController
    before_action { raise Pundit::NotAuthorizedError unless current_user.super_admin? }
    before_action :load_conversation, except: :index

    def index
      @kind = params[:kind].presence_in(%w[services missions]) || "services"
      scope = @kind == "services" ? ServiceRequest.includes(:listing, requester: :profile, provider: :profile) : MissionApplication.includes(:volunteer_mission, user: :profile)
      if params[:user_id].present?
        id = Integer(params[:user_id], exception: false) || -1
        scope = @kind == "services" ? scope.where(requester_id: id).or(scope.where(provider_id: id)) : scope.where(user_id: id)
      end
      if params[:q].present?
        query = "%#{ApplicationRecord.sanitize_sql_like(params[:q].to_s.strip.first(120))}%"
        users = Profile.where("display_name LIKE ?", query).select(:user_id)
        scope = if @kind == "services"
          scope.where(listing_id: Listing.where("title LIKE ?", query).select(:id)).or(scope.where(requester_id: users)).or(scope.where(provider_id: users))
        else
          scope.where(volunteer_mission_id: VolunteerMission.where("title LIKE ?", query).select(:id)).or(scope.where(user_id: users))
        end
      end
      @total = scope.count
      @page = params[:page].to_i.clamp(1, [ (@total / 20.0).ceil, 1 ].max)
      @conversations = scope.order(updated_at: :desc, id: :desc).limit(20).offset((@page - 1) * 20)
    end

    def show
      if params[:access].present?
        authorize_access!
        AuditLog.create!(actor: current_user, target: @conversation, action: "conversation.read", reason: @grant.reason, metadata: { grant_id: @grant.id })
        prepare_messages
      end
    end

    def reveal
      @grant = AuditLog.create!(actor: current_user, target: @conversation, action: "conversation.consulted", reason: params[:reason].to_s.strip)
      @access = verifier.generate({ "actor_id" => current_user.id, "kind" => @kind, "conversation_id" => @conversation.id, "audit_id" => @grant.id }, expires_in: 15.minutes, purpose: "moderation")
      prepare_messages
      render :show
    rescue ActiveRecord::RecordInvalid => error
      @error = error.record.errors.full_messages.join(". ")
      render :show, status: :unprocessable_content
    end

    def moderate
      authorize_access!
      raise ActiveRecord::RecordNotFound unless @kind == "services"
      message = @conversation.messages.find(params[:message_id])
      raise Exchanges::Invalid, "Choisissez masquer ou restaurer." unless %w[hide restore].include?(params[:decision])
      message.with_lock do
        raise Exchanges::Invalid, "Ce message a changé. Consultez à nouveau la conversation." unless (params[:expected_removed] == "true") == message.removed_at.present?
        message.update!(removed_at: params[:decision] == "hide" ? Time.current : nil)
        AuditLog.create!(actor: current_user, target: message, action: "message.#{params[:decision]}", reason: params[:reason].to_s.strip, metadata: { grant_id: @grant.id })
      end
      prepare_messages
      flash.now[:notice] = "Modération enregistrée. Le message original est conservé."
      render :show
    rescue Exchanges::Invalid, ActiveRecord::RecordInvalid => error
      @error = error.message
      prepare_messages
      render :show, status: :unprocessable_content
    end

    def attachment
      authorize_access!
      raise ActiveRecord::RecordNotFound unless @kind == "services"
      message = @conversation.messages.find(params[:message_id])
      raise ActiveRecord::RecordNotFound unless message.attachment.attached?
      AuditLog.create!(actor: current_user, target: message, action: "conversation.attachment_view", reason: @grant.reason, metadata: { grant_id: @grant.id })
      response.headers["X-Content-Type-Options"] = "nosniff"
      send_data message.attachment.download, type: message.attachment.blob.content_type, disposition: "inline", filename: "piece-jointe"
    end

    private

    def verifier = Rails.application.message_verifier("conversation_moderation")

    def load_conversation
      @kind = params[:kind]
      model = { "services" => ServiceRequest, "missions" => MissionApplication }[@kind] || raise(ActiveRecord::RecordNotFound)
      @conversation = model.find(params[:id])
      @title = @kind == "services" ? @conversation.listing.title : @conversation.volunteer_mission.title
      response.headers["Referrer-Policy"] = "no-referrer"
    end

    def authorize_access!
      data = verifier.verified(params[:access].to_s, purpose: "moderation")
      raise Pundit::NotAuthorizedError unless data && data["actor_id"] == current_user.id && data["kind"] == @kind && data["conversation_id"] == @conversation.id
      @grant = AuditLog.find_by(id: data["audit_id"], actor: current_user, target: @conversation, action: "conversation.consulted") || raise(Pundit::NotAuthorizedError)
      @access = params[:access]
    end

    def prepare_messages
      scope = @kind == "services" ? @conversation.messages.includes(:sender, attachment_attachment: :blob) : @conversation.mission_messages.includes(:user)
      @total_messages = scope.count
      @page = params[:page].to_i.clamp(1, [ (@total_messages / 50.0).ceil, 1 ].max)
      @messages = scope.order(:created_at, :id).limit(50).offset((@page - 1) * 50)
    end
  end
end
