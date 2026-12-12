require "net/http"
require "json"
require "base64"
module SeosMail
  class Gmail
    class ProviderError < IOError; end
    class UncertainDelivery < StandardError; end
    attr_accessor :settings
    def initialize(settings = {})
      @settings = settings
    end
    def check_authorization!
      access_token
      true
    end
    def deliver!(mail)
      mail.message_id ||= "#{SecureRandom.uuid}@#{ENV.fetch('SEOS_MAIL_DOMAIN', 'seos.test')}"
      return if ::MailDelivery.exists?(message_id: mail.message_id, status: "sent")
      # Authentication failures happen before any send attempt and can be retried.
      token = access_token
      record = nil
      created = false
      ::MailDelivery.transaction(requires_new: true) do
        record = ::MailDelivery.find_by(message_id: mail.message_id)
        unless record
          record = ::MailDelivery.create!(message_id: mail.message_id)
          created = true
        end
      end
      return if record.status == "sent"
      unless created
        response = api(:get, "https://gmail.googleapis.com/gmail/v1/users/me/messages?q=#{URI.encode_www_form_component("rfc822msgid:#{mail.message_id}")}", token)
        found = response.fetch("messages", []).first
        raise UncertainDelivery, "Envoi incertain : vérifier la boîte d’envoi avant toute nouvelle tentative." unless found
        record.update!(status: "sent", provider_id: found.fetch("id"))
        return
      end
      response = api(:post, "https://gmail.googleapis.com/gmail/v1/users/me/messages/send", token, { raw: Base64.urlsafe_encode64(mail.encoded, padding: false) })
      record.update!(status: "sent", provider_id: response.fetch("id"))
    end
    private
    def access_token
      uri = URI("https://oauth2.googleapis.com/token")
      request = Net::HTTP::Post.new(uri)
      credentials = %w[GMAIL_CLIENT_ID GMAIL_CLIENT_SECRET GMAIL_REFRESH_TOKEN].map do |key|
        value = ENV.fetch(key) { nil }
        raise ProviderError, "Configuration Gmail incomplète : #{key}." if value.blank?
        value
      end
      request.set_form_data(client_id: credentials[0], client_secret: credentials[1], refresh_token: credentials[2], grant_type: "refresh_token")
      token = perform(uri, request)["access_token"]
      raise ProviderError, "Réponse d’authentification Gmail invalide." unless token.is_a?(String) && token.present?
      token
    end
    def api(method, url, token, payload = nil)
      uri = URI(url)
      request = (method == :post ? Net::HTTP::Post : Net::HTTP::Get).new(uri)
      request["Authorization"] = "Bearer #{token}"
      request["Content-Type"] = "application/json"
      request.body = payload.to_json if payload
      perform(uri, request)
    end
    def perform(uri, request)
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 15, write_timeout: 15) { |http| http.request(request) }
      unless response.is_a?(Net::HTTPSuccess)
        stage = uri.host == "oauth2.googleapis.com" ? "authentification Gmail" : "API Gmail"
        raise ProviderError, "Échec #{stage} (HTTP #{response.code}#{error_code(response.body)})."
      end
      JSON.parse(response.body)
    rescue JSON::ParserError, KeyError
      raise ProviderError, "Réponse de messagerie invalide."
    end
    def error_code(body)
      data = JSON.parse(body)
      error = data.is_a?(Hash) ? data["error"] : nil
      code = error.is_a?(Hash) ? error.dig("errors", 0, "reason") : error
      allowed = %w[invalid_grant invalid_client unauthorized_client invalid_request invalid_scope access_denied authError forbidden insufficientPermissions accessNotConfigured rateLimitExceeded userRateLimitExceeded dailyLimitExceeded backendError]
      allowed.include?(code) ? " ; #{code}" : ""
    rescue JSON::ParserError, TypeError
      ""
    end
  end
end
