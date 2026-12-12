module Account
  class ClosuresController < BaseController
    include AccountRecoveryAccess
    rate_limit to: 5, within: 5.minutes, only: :create, store: Rack::Attack.cache.store

    def show
    end

    def create
      unless params[:confirmation] == "1" && current_user.valid_password?(params[:current_password].to_s)
        flash.now[:alert] = "Confirmez votre mot de passe actuel et cochez la confirmation pour continuer."
        return render :show, status: :unprocessable_content
      end
      closure = Accounts::Closure.request!(user: current_user)
      start_account_recovery!(closure)
      redirect_to account_recovery_path, notice: "Votre compte est désactivé. Sa suppression définitive est programmée dans 15 jours.", status: :see_other
    end
  end
end
