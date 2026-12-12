require Rails.root.join("lib/seos_mail/gmail")
ActionMailer::Base.add_delivery_method :gmail_smtp, SeosMail::Gmail
