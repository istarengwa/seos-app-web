require "net/smtp"
require "mail/smtp_envelope"

module SeosMail
  class Gmail
    class ConfigurationError < StandardError; end
    class TemporaryError < IOError; end
    class SendRejected < StandardError; end
    class UncertainDelivery < StandardError; end

    attr_accessor :settings

    def initialize(settings = {})
      @settings = settings
    end

    def check_authorization!
      with_session { |_smtp| true }
    end

    def deliver!(mail)
      mail.message_id ||= "#{SecureRandom.uuid}@#{ENV.fetch('SEOS_MAIL_DOMAIN', 'seos.test')}"
      return if MailDelivery.exists?(message_id: mail.message_id, status: "sent")

      envelope = Mail::SmtpEnvelope.new(mail)
      with_session do |smtp|
        # The unique index also guards against two workers handling the same message.
        inserted = MailDelivery.insert({ message_id: mail.message_id, status: "uncertain" }, unique_by: :message_id)
        record = MailDelivery.find_by!(message_id: mail.message_id)
        next if record.status == "sent"
        raise UncertainDelivery, "Envoi incertain. Vérifier les messages envoyés dans Gmail." if inserted.rows.empty?

        transmit(smtp, envelope, record)
        record.update!(status: "sent")
      end
    end

    private

    def transmit(smtp, envelope, record)
      smtp.send_message(envelope.message, envelope.from, envelope.to)
    rescue Net::SMTPServerBusy, Net::SMTPFatalError, Net::SMTPSyntaxError
      # An explicit rejection means no delivery. Only temporary errors are retried.
      record.destroy!
      raise
    rescue Net::SMTPError, IOError, Timeout::Error, SystemCallError, OpenSSL::SSL::SSLError
      # A lost acknowledgement after DATA cannot be reconciled via SMTP alone.
      raise UncertainDelivery, "Réponse SMTP perdue. Vérifier les messages envoyés dans Gmail.", cause: nil
    end

    def with_session(&block)
      user = ENV["GMAIL_SMTP_USER"].presence || Mail::Address.new(ENV["SEOS_MAIL_FROM"].to_s).address
      password = ENV["GMAIL_APP_PASSWORD"].to_s.delete(" \t\r\n")
      raise ConfigurationError, "Adresse Gmail manquante ou invalide." unless user.to_s.match?(/\A[^\s@]+@[^\s@]+\z/)
      raise ConfigurationError, "GMAIL_APP_PASSWORD doit contenir 16 caractères." unless password.length == 16

      smtp = Net::SMTP.new("smtp.gmail.com", 587, starttls: :always, tls_verify: true)
      smtp.open_timeout = 5
      smtp.read_timeout = 15
      smtp.start(ENV.fetch("SEOS_PUBLIC_HOST", "localhost"), user, password, :plain, &block)
    rescue Mail::Field::ParseError
      raise ConfigurationError, "Adresse Gmail invalide.", cause: nil
    rescue Net::SMTPAuthenticationError
      raise ConfigurationError, "Authentification SMTP refusée. Vérifier la boîte Gmail et son mot de passe d’application.", cause: nil
    rescue Net::SMTPUnsupportedCommand, OpenSSL::SSL::SSLError
      raise ConfigurationError, "Connexion SMTP sécurisée impossible. Vérifier STARTTLS et les certificats.", cause: nil
    rescue Net::SMTPServerBusy, SocketError, IOError, Timeout::Error, SystemCallError
      raise TemporaryError, "SMTP Gmail temporairement indisponible sur le port 587.", cause: nil
    rescue Net::SMTPError
      raise SendRejected, "Requête refusée par le serveur SMTP Gmail.", cause: nil
    end
  end
end
