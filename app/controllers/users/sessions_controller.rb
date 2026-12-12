module Users
  class SessionsController < Devise::SessionsController
    include AccountRecoveryAccess
    skip_before_action :verify_login_session, only: :create
    before_action :private_response
    def create
      user = User.find_for_database_authentication(email: params.dig(:user, :email).to_s)
      closure = user&.pending_account_closure
      if closure&.recoverable? && user.confirmed? && !user.access_locked? && user.valid_password?(params.dig(:user, :password).to_s)
        start_account_recovery!(closure)
        return redirect_to account_recovery_path, status: :see_other
      end
      organization_invitation_id = session[:organization_invitation_id]
      invitation_id = session[:chain_invitation_id]
      super do |user|
        # A failed login recalls #new with the original CSRF token. Rotate the
        # session only after authentication succeeds, then restore Warden's login.
        reset_session
        sign_in(resource_name, user, force: true)
        set_flash_message!(:notice, :signed_in)
        session[:organization_invitation_id] = organization_invitation_id if organization_invitation_id.is_a?(Integer)
        session[:chain_invitation_id] = invitation_id if invitation_id.is_a?(Integer)
        _record, token = LoginSession.issue!(user: user, user_agent: request.user_agent)
        session[:login_token] = token
      end
    end

    def destroy
      current_login_session&.revoke!
      super
      reset_session
    end
  end
end
