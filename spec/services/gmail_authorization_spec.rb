require "rails_helper"

RSpec.describe "Diagnostic d’autorisation Gmail", type: :service do
  before do
    allow(ENV).to receive(:fetch).and_call_original
    %w[GMAIL_CLIENT_ID GMAIL_CLIENT_SECRET GMAIL_REFRESH_TOKEN].each { |key| allow(ENV).to receive(:fetch).with(key).and_return("test") }
  end

  it "vérifie OAuth sans envoyer de message ni exposer le jeton" do
    stub_request(:post, "https://oauth2.googleapis.com/token").to_return(body: { access_token: "SECRET" }.to_json)
    expect(SeosMail::Gmail.new.check_authorization!).to be(true)
    expect(MailDelivery.count).to eq(0)
    expect(a_request(:post, "https://gmail.googleapis.com/gmail/v1/users/me/messages/send")).not_to have_been_made
  end

  it "précise le motif OAuth connu sans exposer la réponse de Google" do
    stub_request(:post, "https://oauth2.googleapis.com/token").to_return(status: 400, body: { error: "invalid_grant", error_description: "SECRET" }.to_json)
    expect { SeosMail::Gmail.new.check_authorization! }.to raise_error(SeosMail::Gmail::ProviderError) { |error|
      expect(error.message).to include("authentification Gmail", "400", "invalid_grant")
      expect(error.message).not_to include("SECRET")
    }
  end

  it "ne recopie ni un code arbitraire ni une réponse illisible" do
    [ { error: "SECRET" }.to_json, "SECRET" ].each do |body|
      stub_request(:post, "https://oauth2.googleapis.com/token").to_return(status: 400, body: body)
      expect { SeosMail::Gmail.new.check_authorization! }.to raise_error(SeosMail::Gmail::ProviderError) { |error| expect(error.message).not_to include("SECRET") }
    end
  end

  it "signale une variable absente et permet de réessayer après correction OAuth" do
    allow(ENV).to receive(:fetch).with("GMAIL_REFRESH_TOKEN").and_return("")
    expect { SeosMail::Gmail.new.check_authorization! }.to raise_error(SeosMail::Gmail::ProviderError, /GMAIL_REFRESH_TOKEN/)
    allow(ENV).to receive(:fetch).with("GMAIL_REFRESH_TOKEN").and_return("test")
    auth = stub_request(:post, "https://oauth2.googleapis.com/token").to_return(status: 400, body: { error: "invalid_grant" }.to_json)
    mail = Mail.new(from: "from@example.test", to: "to@example.test", body: "Bonjour", message_id: "retry@example.test")
    expect { SeosMail::Gmail.new.deliver!(mail) }.to raise_error(SeosMail::Gmail::ProviderError)
    expect(MailDelivery.count).to eq(0)

    remove_request_stub(auth)
    stub_request(:post, "https://oauth2.googleapis.com/token").to_return(body: { access_token: "test" }.to_json)
    send_stub = stub_request(:post, "https://gmail.googleapis.com/gmail/v1/users/me/messages/send").to_return(body: { id: "sent" }.to_json)
    SeosMail::Gmail.new.deliver!(mail)
    expect(send_stub).to have_been_requested.once
    expect(MailDelivery.last.status).to eq("sent")
  end
end
