require "rails_helper"

RSpec.describe "Fermeture du compte avec délai de récupération", type: :system do
  it "explique les conséquences, désactive puis restaure le compte sur mobile et ordinateur" do
    member = create(:profile, display_name: "Camille").user
    listing = create(:listing, user: member)
    fund_points(member, 40)
    visit new_user_session_path
    fill_in "E-mail", with: member.email
    fill_in "Mot de passe", with: "UnMotDePasseSolide!42"
    click_button "Se connecter"
    expect(page).to have_current_path(account_root_path)
    within ".account-workspace" do
      click_link "Supprimer mon compte"
    end
    expect(page).to have_content("15 jours pour changer d’avis")
    [ 1440, 375 ].each do |width|
      resize_viewport(width)
      expect(page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")).to be(true)
      expect(page).to be_axe_clean.within("#main-content").according_to(:wcag2a, :wcag2aa)
      page.save_screenshot(Rails.root.join("tmp/screenshots/account-closure-#{width}.png"))
    end
    fill_in "Votre mot de passe actuel", with: "UnMotDePasseSolide!42"
    check "J’ai compris que je dispose de 15 jours"
    click_button "Programmer la suppression de mon compte"
    expect(page).to have_current_path(account_recovery_path)
    expect(page).to have_content("Vous pouvez encore changer d’avis")
    expect(member.reload).to be_closing
    expect(page).not_to have_css(".account-sidebar")
    [ 1440, 375 ].each do |width|
      resize_viewport(width)
      expect(page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")).to be(true)
      expect(page).to be_axe_clean.within("#main-content").according_to(:wcag2a, :wcag2aa)
      page.save_screenshot(Rails.root.join("tmp/screenshots/account-recovery-#{width}.png"))
    end
    click_button "Annuler la suppression et récupérer mon compte"
    expect(page).to have_current_path(account_root_path)
    expect(page).to have_content("Suppression annulée")
    expect(page).to have_content("40 PS")
    expect(member.reload).to be_active
    expect(listing.reload).to be_publicly_visible
  end
end
