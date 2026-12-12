module Accounts
  class Closure
    GRACE_PERIOD = 15.days

    def self.request!(user:)
      closure = AccountClosure.transaction do
        # Serialize requests from the last two administrators as well as an
        # individual's concurrent requests. SQLite serializes its writes itself.
        if AccountClosure.connection.adapter_name == "PostgreSQL"
          AccountClosure.connection.execute("SELECT pg_advisory_xact_lock(8041, 1)")
        end
        user.with_lock do
          existing = AccountClosure.pending.find_by(user: user)
          next existing if existing
          raise Exchanges::Invalid, "Ce compte ne peut pas être fermé dans son état actuel." unless user.active? && user.confirmed?
          if user.super_admin? && !User.where(role: :super_admin, status: :active).where.not(id: user.id).where.not(confirmed_at: nil).exists?
            raise Exchanges::Invalid, "Désignez un autre super administrateur avant de supprimer votre compte."
          end
          user.organization_memberships.active.where(role: :owner).includes(:organization).each do |membership|
            others = membership.organization.organization_memberships.active.where(role: :owner).where.not(user: user).joins(:user).where(users: { status: :active })
            raise Exchanges::Invalid, "Transférez la propriété de #{membership.organization.name} à un autre membre actif avant de supprimer votre compte." unless others.exists?
          end
          requested_at = Time.current
          record = AccountClosure.create!(user: user, requested_at: requested_at, erase_at: requested_at + GRACE_PERIOD)
          user.update!(status: :closing)
          user.login_sessions.active.update_all(revoked_at: Time.current)
          AuditLog.create!(actor: user, target: record, action: "account.closure_requested", reason: "Suppression du compte demandée par son titulaire ; délai de 15 jours.")
          record
        end
      end
      # The recurring sweep also finds this row if enqueueing fails after commit.
      AccountErasureJob.set(wait_until: closure.erase_at).perform_later(closure.id)
      closure
    end

    def self.cancel!(closure:)
      closure.user.with_lock do
        closure.lock!
        raise Exchanges::Invalid, "Le délai de récupération est terminé ou cette demande n’est plus active." unless closure.recoverable?
        closure.update!(cancelled_at: Time.current)
        # A suspension imposed by moderation during the grace period stays in force.
        closure.user.update!(status: :active) if closure.user.closing?
        AuditLog.create!(actor: closure.user, target: closure, action: "account.closure_cancelled", reason: "Suppression annulée par le titulaire pendant le délai de récupération.")
      end
    end

    def self.erase!(closure:)
      closure.user.with_lock do
        closure.lock!
        return unless closure.pending? && closure.erase_at <= Time.current
        Erasure.new(closure.user).call
        closure.update!(completed_at: Time.current)
        AuditLog.create!(actor: closure.user, target: closure, action: "account.erased", reason: "Données personnelles effacées après le délai de 15 jours ; historique anonyme des échanges conservé.")
      end
    end
  end
end
