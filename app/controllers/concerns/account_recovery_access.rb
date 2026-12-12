module AccountRecoveryAccess
  private

  def start_account_recovery!(closure)
    # Do not run Warden authentication here: the verified credentials belong to
    # an inactive account and must only grant access to the recovery screen.
    warden.logout(:user)
    @current_user = nil
    reset_session
    session[:account_recovery] = {
      "closure_id" => closure.id, "expires_at" => 15.minutes.from_now.to_i,
      "credential" => Digest::SHA256.hexdigest(closure.user.encrypted_password)
    }
  end

  def recovery_closure
    grant = session[:account_recovery]
    return unless grant.is_a?(Hash) && grant["expires_at"].to_i > Time.current.to_i
    closure = AccountClosure.includes(:user).find_by(id: grant["closure_id"])
    return unless closure&.pending? && !closure.user.anonymized?
    expected = Digest::SHA256.hexdigest(closure.user.encrypted_password)
    closure if ActiveSupport::SecurityUtils.secure_compare(expected, grant["credential"].to_s)
  end
end
