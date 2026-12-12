module Accounts
  # This is the narrowly scoped privacy exception to immutable content inputs.
  # update_all still uses Rails attribute encryption. IDs, amounts, balances,
  # sources, positions and links in the shared registers are never rewritten.
  class Erasure
    REMOVED = "Contenu supprimé à la demande de son auteur."

    def initialize(user)
      @user = user
    end

    def call
      purge_files!
      erase_profile_and_listings!
      erase_conversations!
      erase_community!
      erase_private_records!
      erase_credentials!
    end

    private

    attr_reader :user

    def purge_files!
      owners = {
        "Profile" => Profile.where(user: user), "Listing" => user.listings,
        "Message" => Message.where(sender: user), "UserAchievement" => UserAchievement.where(user: user),
        "Testimonial" => Testimonial.where(user: user), "DataRequest" => DataRequest.where(user: user)
      }
      owners.each do |type, records|
        ActiveStorage::Attachment.where(record_type: type, record_id: records.select(:id)).find_each(&:purge)
      end
    end

    def erase_profile_and_listings!
      Profile.where(user: user).update_all(display_name: "Ancien membre", public_slug: SecureRandom.hex(20),
        status: "anonymized", bio: nil, public_city: nil, skills: nil, languages: nil,
        phone: nil, address_line: nil, phone_sharing_policy: "nobody")
      user.listings.find_each do |listing|
        Listing.where(id: listing.id).update_all(title: "Annonce retirée", slug: SecureRandom.hex(20),
          description: nil, address_line: nil, availability: nil, city: nil,
          latitude: nil, longitude: nil, status: "removed", moderation_hold: true)
      end
      Comment.where(user: user).update_all(body: REMOVED, removed_at: Time.current)
      reviews = Review.where(author: user).or(Review.where(reviewee: user))
      reviews.update_all(factual_body: nil, response: nil)
    end

    def erase_conversations!
      requests = ServiceRequest.participating(user)
      requests.find_each do |request|
        # Keep the financial snapshot needed to understand the historical ledger.
        terms = request.agreement.slice("points", "payer_id", "payee_id", "valuation_version_id", "points_step", "exchange_mode")
        attributes = { agreement: terms, requester_shared_at: nil, provider_shared_at: nil }
        attributes[:status] = "cancelled" unless %w[completed declined cancelled expired disputed].include?(request.status)
        ServiceRequest.where(id: request.id).update_all(attributes)
      end
      RequestEvent.where(service_request_id: requests.select(:id)).update_all(details: nil)
      Message.where(sender: user).find_each do |message|
        Message.where(id: message.id).update_all(body: REMOVED, removed_at: Time.current, delivery_key: SecureRandom.uuid)
      end
      MissionApplication.where(user: user).update_all(message: REMOVED, status: "withdrawn")
      MissionMessage.where(user: user).find_each do |message|
        MissionMessage.where(id: message.id).update_all(body: REMOVED, delivery_key: SecureRandom.uuid)
      end
    end

    def erase_community!
      HelpChain.where(creator: user).update_all(name: "Chaîne d’entraide")
      services = ChainService.where(provider: user).or(ChainService.where(beneficiary: user))
      services.find_each do |service|
        attributes = { description: REMOVED, invitation_token_digest: SecureRandom.hex(32) }
        attributes[:status] = "cancelled" if service.status == "invited"
        ChainService.where(id: service.id).update_all(attributes)
      end
      Testimonial.where(user: user).update_all(quote: REMOVED, transcript: nil, display_name_snapshot: "Ancien membre",
        public_location_snapshot: nil, decision: nil, status: "removed", removed_at: Time.current)
      UserAchievement.where(user: user).update_all(evidence: REMOVED, decision: nil)
      PointRewardClaim.where(user: user).update_all(evidence: REMOVED, decision: nil)
      TopListingRequest.where(user: user).update_all(reason: nil, status: "rejected")
      Referral.where(referrer: user).or(Referral.where(referred_user: user)).update_all(invalidation_reason: nil)
      ReferralCode.where(owner: user).find_each do |code|
        ReferralCode.where(id: code.id).update_all(code_digest: SecureRandom.hex(32), expires_at: Time.current)
      end
      ReferralLink.where(owner: user).update_all(token: SecureRandom.hex(32))
    end

    def erase_private_records!
      Notification.where(user: user).delete_all
      Favorite.where(user: user).delete_all
      LoginSession.where(user: user).delete_all
      GoogleIdentity.where(user: user).delete_all
      [ user.email, user.unconfirmed_email ].compact.each do |email|
        LoginBlock.where(email_digest: LoginBlock.digest(email)).delete_all
      end
      AdminPermissionGrant.where(user: user).delete_all
      UserBlock.where(user: user).or(UserBlock.where(blocked_user_id: user.id)).delete_all
      OrganizationMembership.where(user: user).update_all(status: "revoked")
      OrganizationInvitation.find_each do |invitation|
        next unless invitation.invited_by_id == user.id || invitation.accepted_by_id == user.id || same_email?(invitation.email)
        OrganizationInvitation.where(id: invitation.id).update_all(email: "deleted@deleted.invalid", revoked_at: Time.current, token_digest: SecureRandom.hex(32))
      end
      ContactRequest.find_each { |contact| contact.delete if same_email?(contact.email) }
      Organization.find_each do |organization|
        Organization.where(id: organization.id).update_all(legal_email: nil) if same_email?(organization.legal_email)
      end
      requests = DataRequest.where(user: user)
      ProviderErasureTask.where(data_request_id: requests.select(:id)).update_all(response: nil)
      requests.update_all(details: nil, response: nil, preview: {}, export_expires_at: nil, status: "completed", completed_at: Time.current)
      TrustAppeal.where(user: user).update_all(statement: REMOVED, decision: nil)
      TrustRiskAssessment.where(user: user).update_all(decision: nil)
      redact_reports!
      PointOperation.where(id: PointEntry.where(point_account_id: PointAccount.where(user: user).select(:id)).select(:point_operation_id))
        .or(PointOperation.where(initiator: user)).update_all(reason: "Opération PS — compte anonymisé")
      PointAdjustment.where(user: user).or(PointAdjustment.where(proposed_by: user)).update_all(reason: "Compte anonymisé")
      redact_audit!
      BulkOperation.where(actor: user).update_all(reason: REMOVED)
      PrivacyRun.where(actor: user).update_all(reason: REMOVED)
      TrustEventCorrection.where(actor: user).update_all(reason: REMOVED)
    end

    def redact_reports!
      scope = Report.where(reporter: user)
      { "Profile" => Profile.where(user: user), "Listing" => user.listings, "Message" => Message.where(sender: user),
        "Comment" => Comment.where(user: user), "Review" => Review.where(author: user).or(Review.where(reviewee: user)),
        "ServiceRequest" => ServiceRequest.participating(user) }.each do |type, records|
        scope = scope.or(Report.where(reportable_type: type, reportable_id: records.select(:id)))
      end
      scope.update_all(reason: "Compte anonymisé", details: nil, resolution: nil)
    end

    def redact_audit!
      scope = AuditLog.where(actor: user).or(AuditLog.where(target: user))
      targets = {
        "Profile" => Profile.where(user: user), "Listing" => user.listings,
        "ServiceRequest" => ServiceRequest.participating(user), "Message" => Message.where(sender: user),
        "Comment" => Comment.where(user: user), "Review" => Review.where(author: user).or(Review.where(reviewee: user)),
        "MissionApplication" => MissionApplication.where(user: user), "MissionMessage" => MissionMessage.where(user: user),
        "UserAchievement" => UserAchievement.where(user: user), "PointRewardClaim" => PointRewardClaim.where(user: user),
        "Testimonial" => Testimonial.where(user: user), "DataRequest" => DataRequest.where(user: user),
        "TopListingRequest" => TopListingRequest.where(user: user), "TrustAppeal" => TrustAppeal.where(user: user),
        "TrustRiskAssessment" => TrustRiskAssessment.where(user: user),
        "ChainService" => ChainService.where(provider: user).or(ChainService.where(beneficiary: user)),
        "PointOperation" => PointOperation.where(id: PointEntry.where(point_account_id: PointAccount.where(user: user).select(:id)).select(:point_operation_id))
      }
      targets.each do |type, records|
        scope = scope.or(AuditLog.where(target_type: type, target_id: records.select(:id)))
      end
      scope.update_all(reason: "Compte anonymisé", metadata: {})
    end

    def erase_credentials!
      user.update_columns(email: "deleted-#{SecureRandom.uuid}@deleted.invalid", unconfirmed_email: nil,
        encrypted_password: "", confirmation_token: nil, confirmation_sent_at: nil, confirmed_at: nil,
        reset_password_token: nil, reset_password_sent_at: nil, locked_at: nil, failed_attempts: 0,
        pending_referral_link_id: nil, email_notifications: false, role: "member", status: "anonymized", updated_at: Time.current)
    end

    def same_email?(value)
      value.present? && [ user.email, user.unconfirmed_email ].compact.include?(value.strip.downcase)
    end
  end
end
