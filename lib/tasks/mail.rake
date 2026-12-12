namespace :seos do
  namespace :mail do
    desc "Check Gmail OAuth credentials without sending mail or displaying secrets"
    task check: :environment do
      SeosMail::Gmail.new.check_authorization!
      puts "Gmail OAuth : autorisation valide. Aucun e-mail envoyé."
    rescue SeosMail::Gmail::ProviderError, IOError, Timeout::Error => error
      abort "Gmail OAuth : #{error.message}"
    end
  end
end
