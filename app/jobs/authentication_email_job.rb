class AuthenticationEmailJob < ApplicationJob
  self.log_arguments = false
  retry_on IOError, Timeout::Error, wait: :polynomially_longer, attempts: 5
  discard_on ActiveJob::DeserializationError

  def perform(user, notification, *args)
    user.reload
    return if user.closing? || user.anonymized?
    return unless current_token?(user, notification, args.first)

    message = user.send(:devise_mailer).public_send(notification, user, *args)
    # Keep one identifier across retries so Gmail can reconcile an uncertain send.
    message.message.message_id = "auth-#{job_id}@#{ENV.fetch('SEOS_MAIL_DOMAIN', 'seos.test')}"
    message.deliver_now
  end

  private

  def current_token?(user, notification, token)
    case notification
    when "confirmation_instructions"
      (user.pending? || user.unconfirmed_email.present?) &&
        token.present? && user.confirmation_token == token
    when "reset_password_instructions"
      user.reset_password_period_valid? &&
        user.reset_password_token == Devise.token_generator.digest(User, :reset_password_token, token)
    else
      true
    end
  end
end
