require "rails_helper"

RSpec.describe "Échecs de connexion avec protection CSRF", type: :request do
  around do |example|
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  def login_form_token
    Nokogiri::HTML(response.body).at_css('form[action="/auth/connexion"] input[name="authenticity_token"]')["value"]
  end

  it "réaffiche le formulaire après un mauvais mot de passe puis accepte une nouvelle tentative" do
    user = create(:user)
    get new_user_session_path
    post user_session_path, params: { authenticity_token: login_form_token, user: { email: user.email, password: "incorrect" } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Heureux de vous revoir")
    expect(Nokogiri::HTML(response.body).at_css('[role="alert"]').text).to include("mot de passe incorrect")
    expect(LoginSession.count).to eq(0)

    post user_session_path, params: { authenticity_token: login_form_token, user: { email: user.email, password: "UnMotDePasseSolide!42" } }
    expect(response).to redirect_to(account_root_path)
    follow_redirect!
    expect(response).to have_http_status(:ok)
    expect(user.login_sessions.active.count).to eq(1)
  end

  it "refuse encore une connexion sans jeton CSRF" do
    user = create(:user)
    get new_user_session_path
    post user_session_path, params: { user: { email: user.email, password: "UnMotDePasseSolide!42" } }
    expect(response).to have_http_status(:unprocessable_content)
    expect(LoginSession.count).to eq(0)
  end
end
