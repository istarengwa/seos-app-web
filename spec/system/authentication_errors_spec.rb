require "rails_helper"

RSpec.describe "Messages d’authentification", type: :system do
  around do |example|
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  def expect_readable_message
    message = find(".auth-card .flash-message")
    header = find(".topbar")
    expect(message.native.rect.y).to be >= header.native.rect.y + header.native.rect.height
    expect(page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")).to be(true)
    expect(page).to be_axe_clean.within("#main-content").according_to(:wcag2a, :wcag2aa)
  end

  [ 375, 1440 ].each do |width|
    it "affiche la confirmation attendue dans le panneau de connexion après inscription à #{width} pixels" do
      resize_viewport(width)
      visit new_user_registration_path
      fill_in "E-mail", with: "nouveau@example.test"
      fill_in "Mot de passe", with: "UnMotDePasseSolide!42", exact: true
      fill_in "Confirmer le mot de passe", with: "UnMotDePasseSolide!42"
      click_button "Créer mon compte"

      expect(page).to have_current_path(new_user_session_path)
      expect(page).to have_css('.auth-card [role="status"]', text: "Compte créé.")
      expect(page).to have_link("Renvoyer l’e-mail de confirmation")
      expect_readable_message
      page.save_screenshot(Rails.root.join("tmp/screenshots/auth-signup-#{width}.png"))
    end

    it "affiche les erreurs près du formulaire et permet de se reconnecter à #{width} pixels" do
      user = create(:user)
      pending = create(:user, :unconfirmed)
      resize_viewport(width)
      visit new_user_session_path
      fill_in "E-mail", with: user.email
      fill_in "Mot de passe", with: "MotDePasseIncorrect"
      click_button "Se connecter"

      expect(page).to have_css('.auth-card [role="alert"]', text: /mot de passe incorrect/)
      expect(page).to have_field("E-mail", with: user.email)
      expect_readable_message
      page.save_screenshot(Rails.root.join("tmp/screenshots/auth-login-error-#{width}.png"))

      fill_in "E-mail", with: pending.email
      fill_in "Mot de passe", with: "UnMotDePasseSolide!42"
      click_button "Se connecter"
      expect(page).to have_css('.auth-card [role="alert"]', text: /confirmer/)
      expect_readable_message
      page.save_screenshot(Rails.root.join("tmp/screenshots/auth-unconfirmed-#{width}.png"))

      fill_in "E-mail", with: user.email
      fill_in "Mot de passe", with: "UnMotDePasseSolide!42"
      click_button "Se connecter"
      expect(page).to have_current_path(account_root_path)
      expect(page).to have_css('.account-workspace [role="status"]')
    end

    it "affiche les retours de récupération et de renvoi de confirmation à #{width} pixels" do
      user = create(:user, :unconfirmed)
      resize_viewport(width)
      visit new_user_password_path
      fill_in "E-mail", with: user.email
      click_button "Envoyer les instructions"
      expect(page).to have_css('.auth-card [role="status"]', text: I18n.t("devise.passwords.send_paranoid_instructions"))
      expect_readable_message
      page.save_screenshot(Rails.root.join("tmp/screenshots/auth-password-instructions-#{width}.png"))

      click_link "Renvoyer l’e-mail de confirmation"
      fill_in "E-mail", with: user.email
      click_button "Envoyer les instructions"
      expect(page).to have_css('.auth-card [role="status"]', text: I18n.t("devise.confirmations.send_paranoid_instructions"))
      expect_readable_message
    end
  end
end
