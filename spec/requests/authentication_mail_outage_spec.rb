require "rails_helper"

RSpec.describe "Authentification pendant une panne Gmail", type: :request do
  around do |example|
    previous = ActionMailer::Base.delivery_method
    ActionMailer::Base.delivery_method = :gmail
    example.run
  ensure
    ActionMailer::Base.delivery_method = previous
  end

  before do
    stub_request(:post, "https://oauth2.googleapis.com/token").to_return(status: 400, body: { error: "invalid_grant" }.to_json)
  end

  it "crée le compte et met la confirmation en file sans attendre Gmail" do
    post user_registration_path, params: { user: { email: "nouveau@example.test", password: "UnMotDePasseSolide!42", password_confirmation: "UnMotDePasseSolide!42" } }
    expect(response).to have_http_status(:see_other)
    user = User.find_by!(email: "nouveau@example.test")
    expect(user).to be_pending
    expect(AuthenticationEmailJob).to have_been_enqueued.with(user, "confirmation_instructions", kind_of(String), {})
    expect(a_request(:post, "https://oauth2.googleapis.com/token")).not_to have_been_made
  end

  it "répond de la même façon aux récupérations connues ou inconnues, y compris via Turbo" do
    user = create(:user)
    [ user.email, "absent@example.test" ].each do |email|
      post user_password_path, params: { user: { email: email } }, headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }
      expect(response).to have_http_status(:see_other)
      follow_redirect!
      expect(response.body).to include(I18n.t("devise.passwords.send_paranoid_instructions"))
    end
    expect(AuthenticationEmailJob).to have_been_enqueued.with(user, "reset_password_instructions", kind_of(String), {})
    expect(a_request(:post, "https://oauth2.googleapis.com/token")).not_to have_been_made
  end

  it "met le renvoi de confirmation en file et affiche les instructions" do
    user = create(:user, :unconfirmed)
    clear_enqueued_jobs
    post user_confirmation_path, params: { user: { email: user.email } }, headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }
    expect(response).to have_http_status(:see_other)
    expect(AuthenticationEmailJob).to have_been_enqueued.with(user, "confirmation_instructions", kind_of(String), {})
    follow_redirect!
    expect(response.body).to include(I18n.t("devise.confirmations.send_paranoid_instructions"))
  end
end
