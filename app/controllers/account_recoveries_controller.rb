class AccountRecoveriesController < ApplicationController
  include AccountRecoveryAccess
  before_action :private_response
  rate_limit to: 5, within: 5.minutes, only: :create, store: Rack::Attack.cache.store

  def show
    @closure = recovery_closure
    if @closure && !@closure.recoverable?
      session.delete(:account_recovery)
      @closure = nil
      flash.now[:alert] = "Le délai de 15 jours est terminé. Ce compte ne peut plus être récupéré."
    end
  end

  def create
    user = User.find_for_database_authentication(email: params[:email].to_s)
    closure = user&.pending_account_closure
    if closure&.recoverable? && user.confirmed? && user.valid_for_authentication? { user.valid_password?(params[:password].to_s) }
      start_account_recovery!(closure)
      redirect_to account_recovery_path, status: :see_other
    else
      flash.now[:alert] = "Récupération impossible. Vérifiez vos identifiants et que le délai de 15 jours n’est pas dépassé."
      render :show, status: :unprocessable_content
    end
  end

  def update
    closure = recovery_closure
    raise Pundit::NotAuthorizedError unless closure
    Accounts::Closure.cancel!(closure: closure)
    reset_session
    user = closure.user
    if user.active_for_authentication?
      _record, token = LoginSession.issue!(user: user, user_agent: request.user_agent)
      session[:login_token] = token
      sign_in :user, user
      redirect_to account_root_path, notice: "Suppression annulée. Votre compte, vos données et votre progression sont conservés.", status: :see_other
    else
      redirect_to new_user_session_path, notice: "Suppression annulée. Les restrictions de connexion appliquées à votre compte restent en vigueur.", status: :see_other
    end
  end
end
