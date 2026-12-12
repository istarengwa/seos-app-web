require "rails_helper"

RSpec.describe "Suppression et récupération du compte", type: :request do
  let(:user) { create(:profile).user }

  it "requiert une session, le mot de passe actuel et un consentement explicite" do
    get account_closure_path
    expect(response).to redirect_to(new_user_session_path)
    login user
    get account_closure_path
    expect(response.body).to include("15 jours", "définitive", "Ancien membre")
    expect(response.headers["Cache-Control"]).to include("no-store")
    post account_closure_path, params: { current_password: "incorrect", confirmation: "1" }
    expect(response).to have_http_status(:unprocessable_content)
    post account_closure_path, params: { current_password: "UnMotDePasseSolide!42" }
    expect(response).to have_http_status(:unprocessable_content)
    expect(AccountClosure.count).to eq(0)
  end

  it "ferme toutes les sessions, ignore un autre identifiant envoyé et récupère uniquement son compte" do
    other = create(:user)
    login user
    post account_closure_path, params: { current_password: "UnMotDePasseSolide!42", confirmation: "1", user_id: other.id, erase_at: 1.second.from_now }
    expect(response).to redirect_to(account_recovery_path)
    expect(user.reload).to be_closing
    expect(other.reload).to be_active
    get account_recovery_path
    expect(response.body).to include("Annuler la suppression et récupérer mon compte", "heure de Paris")
    get account_root_path
    expect(response).to redirect_to(new_user_session_path)
    # Checking account access must not grant a normal session through recovery.
    login user
    expect(response).to redirect_to(account_recovery_path)
    expect(user.login_sessions.active).not_to exist
    patch account_recovery_path, params: { user_id: other.id }
    expect(response).to redirect_to(account_root_path)
    expect(user.reload).to be_active
    get account_root_path
    expect(response).to have_http_status(:ok)
    expect(user.login_sessions.active.count).to eq(1)
  end

  it "vérifie à nouveau les identifiants hors session et refuse une annulation sans preuve" do
    closure = Accounts::Closure.request!(user: user)
    patch account_recovery_path
    expect(response).to have_http_status(:forbidden)
    post account_recovery_path, params: { email: user.email, password: "incorrect" }
    expect(response).to have_http_status(:unprocessable_content)
    expect(closure.reload).to be_pending
    post account_recovery_path, params: { email: user.email, password: "UnMotDePasseSolide!42" }
    expect(response).to redirect_to(account_recovery_path)
    travel 16.minutes do
      patch account_recovery_path
      expect(response).to have_http_status(:forbidden)
    end
  end

  it "ne réactive jamais un compte après l’échéance même avec une session de récupération valide" do
    closure = Accounts::Closure.request!(user: user)
    travel_to closure.erase_at - 1.minute do
      post account_recovery_path, params: { email: user.email, password: "UnMotDePasseSolide!42" }
      expect(response).to redirect_to(account_recovery_path)
    end
    travel_to closure.erase_at, with_usec: true do
      patch account_recovery_path
      expect(response).to have_http_status(:unprocessable_content)
      post account_recovery_path, params: { email: user.email, password: "UnMotDePasseSolide!42" }
      expect(response).to have_http_status(:unprocessable_content)
      expect(user.reload).to be_closing
      AccountErasureJob.perform_now(closure.id)
      expect(user.reload).to be_anonymized
    end
  end

  it "empêche un ancien accès de récupération d’annuler une nouvelle demande" do
    closure = Accounts::Closure.request!(user: user)
    post account_recovery_path, params: { email: user.email, password: "UnMotDePasseSolide!42" }
    Accounts::Closure.cancel!(closure: closure)
    next_closure = Accounts::Closure.request!(user: user)
    patch account_recovery_path
    expect(response).to have_http_status(:forbidden)
    expect(next_closure.reload).to be_pending
  end

  it "bloque les nouveaux messages et les accords pendant la désactivation" do
    request = create(:service_request, requester: user, status: "accepted")
    Accounts::Closure.request!(user: user)
    login request.provider
    post account_service_request_messages_path(request), params: { message: { body: "Nouveau message", delivery_key: SecureRandom.uuid } }
    expect(response).to have_http_status(:unprocessable_content)
    expect(request.messages.count).to eq(0)
    expect { Exchanges.transition!(request: request, actor: request.provider, action: "propose", terms: { scheduled_at: 1.day.from_now.iso8601, mode: "remote", location: "Appel" }) }.to raise_error(Exchanges::Invalid, /pause/)
  end

  it "permet la récupération via une identité Google déjà liée sans ouvrir de session normale" do
    GoogleIdentity.create!(user: user, uid: "closure-google-sub")
    closure = Accounts::Closure.request!(user: user)
    OmniAuth.config.test_mode = true
    OmniAuth.config.mock_auth[:google_oauth2] = OmniAuth::AuthHash.new(provider: "google_oauth2", uid: "closure-google-sub", info: { email_verified: true, email: user.email })
    get user_google_oauth2_omniauth_callback_path
    expect(response).to redirect_to(account_recovery_path)
    expect(LoginSession.active.where(user: user)).not_to exist
    expect(closure.reload).to be_pending
    patch account_recovery_path
    expect(response).to redirect_to(account_root_path)
    expect(user.reload).to be_active
  ensure
    OmniAuth.config.test_mode = false
    OmniAuth.config.mock_auth[:google_oauth2] = nil
  end
end
