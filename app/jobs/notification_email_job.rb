class NotificationEmailJob < ApplicationJob
  retry_on IOError, Timeout::Error, wait: :polynomially_longer, attempts: 3
  discard_on ActiveJob::DeserializationError
  def perform(notification)
    if ActionMailer::Base.delivery_method == :gmail_smtp
      deliver_notice(notification)
    else
      notification.with_lock { deliver_notice(notification) }
    end
  end
  private
  def deliver_notice(notification)
    return unless AppFeatures.notice_allowed?(notification)
    return if notification.emailed_at || !notification.user.email_notifications? || !notification.user.active_for_authentication?
    NotificationMailer.notice(notification).deliver_now
    notification.update!(emailed_at: Time.current)
  end
end
