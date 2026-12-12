require "rails_helper"

RSpec.describe AuthenticationEmailJob, type: :job do
  include ActiveJob::TestHelper

  around do |example|
    previous_delivery = ActionMailer::Base.delivery_method
    example.run
  ensure
    ActionMailer::Base.delivery_method = previous_delivery
  end

  it "envoie un lien de confirmation utilisable depuis la file de tâches" do
    user = create(:user, :unconfirmed)
    token = user.instance_variable_get(:@raw_confirmation_token)
    described_class.perform_now(user, "confirmation_instructions", token, {})

    mail = ActionMailer::Base.deliveries.last
    expect(mail.to).to eq([ user.email ])
    expect(mail.body.encoded).to include(token)
    expect(user.confirm).to be(true)
  end

  it "ignore les anciens liens de récupération et envoie le lien actuel" do
    user = create(:user)
    old_token = user.send_reset_password_instructions
    current_token = user.send_reset_password_instructions

    expect { described_class.perform_now(user, "reset_password_instructions", old_token, {}) }.not_to change(ActionMailer::Base.deliveries, :count)
    described_class.perform_now(user, "reset_password_instructions", current_token, {})
    expect(ActionMailer::Base.deliveries.last.body.encoded).to include(current_token)
  end

  it "ignore les confirmations déjà utilisées et les récupérations expirées" do
    user = create(:user, :unconfirmed)
    token = user.instance_variable_get(:@raw_confirmation_token)
    user.confirm
    expect { described_class.perform_now(user, "confirmation_instructions", token, {}) }.not_to change(ActionMailer::Base.deliveries, :count)

    token = user.send_reset_password_instructions
    travel 3.hours do
      expect { described_class.perform_now(user, "reset_password_instructions", token, {}) }.not_to change(ActionMailer::Base.deliveries, :count)
    end
  end

  context "avec le SMTP Gmail" do
    let(:smtp) { instance_double(Net::SMTP) }

    before do
      ActionMailer::Base.delivery_method = :gmail_smtp
      allow(ENV).to receive(:[]).and_call_original
      allow(ENV).to receive(:[]).with("GMAIL_APP_PASSWORD").and_return("abcd efgh ijkl mnop")
      allow(ENV).to receive(:[]).with("GMAIL_SMTP_USER").and_return("sender@example.test")
      allow(Net::SMTP).to receive(:new).and_return(smtp)
      allow(smtp).to receive(:open_timeout=)
      allow(smtp).to receive(:read_timeout=)
      allow(smtp).to receive(:start).and_yield(smtp)
    end

    it "réessaie une panne de connexion sans créer d’envoi incertain ni journaliser les jetons" do
      user = create(:user)
      token = user.send_reset_password_instructions
      clear_enqueued_jobs
      allow(smtp).to receive(:start).and_raise(Net::OpenTimeout)

      expect { described_class.perform_now(user, "reset_password_instructions", token, {}) }.to have_enqueued_job(described_class)
      expect(MailDelivery.count).to eq(0)
      expect(described_class.log_arguments).to be(false)
    end

    it "garde le même identifiant lors d’une reprise sans envoyer deux e-mails" do
      user = create(:user)
      token = user.send_reset_password_instructions
      expect(smtp).to receive(:send_message).with(include(token), anything, [ user.email ]).once

      job = described_class.new(user, "reset_password_instructions", token, {})
      2.times { job.perform_now }
      expect(MailDelivery.sole.message_id).to start_with("auth-#{job.job_id}@")
    end
  end
end
