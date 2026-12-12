require "rails_helper"

RSpec.describe SeosMail::Gmail, type: :service do
  let(:smtp) { instance_double(Net::SMTP) }
  let(:mail) { Mail.new(from: "from@example.test", to: "to@example.test", body: "Bonjour", message_id: "test@example.test") }

  before do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("GMAIL_SMTP_USER").and_return("")
    allow(ENV).to receive(:[]).with("SEOS_MAIL_FROM").and_return("SEOS <from@example.test>")
    allow(ENV).to receive(:[]).with("GMAIL_APP_PASSWORD").and_return("abcd efgh ijkl mnop")
    allow(Net::SMTP).to receive(:new).with("smtp.gmail.com", 587, starttls: :always, tls_verify: true).and_return(smtp)
    allow(smtp).to receive(:open_timeout=).with(5)
    allow(smtp).to receive(:read_timeout=).with(15)
    allow(smtp).to receive(:start).and_yield(smtp)
  end

  it "vérifie l’authentification sans envoyer de message" do
    expect(smtp).to receive(:start).with(anything, "from@example.test", "abcdefghijklmnop", :plain).and_yield(smtp)
    expect(smtp).not_to receive(:send_message)
    expect(subject.check_authorization!).to be(true)
    expect(MailDelivery.count).to eq(0)
  end

  it "accepte une boîte de connexion distincte de l’alias expéditeur" do
    allow(ENV).to receive(:[]).with("GMAIL_SMTP_USER").and_return("login@example.test")
    expect(smtp).to receive(:start).with(anything, "login@example.test", anything, :plain).and_yield(smtp)
    expect(smtp).to receive(:send_message).with(include("Bonjour"), "from@example.test", [ "to@example.test" ]).once
    2.times { subject.deliver!(mail) }
    expect(MailDelivery.sole.status).to eq("sent")
  end

  it "refuse une configuration vide avant de se connecter" do
    expect(Net::SMTP).not_to receive(:new)
    allow(ENV).to receive(:[]).with("GMAIL_APP_PASSWORD").and_return(nil)
    expect { subject.check_authorization! }.to raise_error(described_class::ConfigurationError, /GMAIL_APP_PASSWORD/)
    allow(ENV).to receive(:[]).with("SEOS_MAIL_FROM").and_return(nil)
    expect { subject.check_authorization! }.to raise_error(described_class::ConfigurationError, /Adresse Gmail/)
  end

  it "masque les détails des refus d’authentification" do
    allow(smtp).to receive(:start).and_raise(Net::SMTPAuthenticationError.new("535 SECRET"))
    expect { subject.deliver!(mail) }.to raise_error(described_class::ConfigurationError) { |error|
      expect(error.message).to include("Authentification SMTP refusée")
      expect(error.message).not_to include("SECRET")
      expect(error.cause).to be_nil
    }
    expect(MailDelivery.count).to eq(0)
  end

  it "ne rétrograde jamais en clair si STARTTLS manque" do
    allow(smtp).to receive(:start).and_raise(Net::SMTPUnsupportedCommand.new("STARTTLS"))
    expect { subject.check_authorization! }.to raise_error(described_class::ConfigurationError, /STARTTLS/)
  end

  it "permet une reprise après refus temporaire explicite" do
    allow(smtp).to receive(:send_message).and_raise(Net::SMTPServerBusy.new("421 SECRET"))
    expect { subject.deliver!(mail) }.to raise_error(described_class::TemporaryError)
    expect(MailDelivery.count).to eq(0)
    allow(smtp).to receive(:send_message).and_return(true)
    subject.deliver!(mail)
    expect(MailDelivery.sole.status).to eq("sent")
  end

  it "signale un rejet définitif sans le marquer incertain" do
    allow(smtp).to receive(:send_message).and_raise(Net::SMTPFatalError.new("550 SECRET"))
    expect { subject.deliver!(mail) }.to raise_error(described_class::SendRejected)
    expect(MailDelivery.count).to eq(0)
  end

  it "bloque une réémission après une perte de réponse" do
    expect(smtp).to receive(:send_message).once.and_raise(Net::ReadTimeout)
    2.times { expect { subject.deliver!(mail) }.to raise_error(described_class::UncertainDelivery) }
    expect(MailDelivery.sole.status).to eq("uncertain")
  end
end
