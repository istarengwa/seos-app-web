require "rails_helper"

RSpec.describe "Modération, règles de points et annonces", type: :system do
  def sign_in_browser(user)
    visit new_user_session_path
    fill_in "E-mail", with: user.email
    fill_in "Mot de passe", with: "UnMotDePasseSolide!42"
    click_button "Se connecter"
    expect(page).to have_current_path(account_root_path)
  end

  it "consulte et modère une conversation depuis le panneau super-admin avec un motif" do
    admin = create(:user, :super_admin)
    conversation = create(:service_request)
    message = conversation.messages.create!(sender: conversation.requester, body: "Demande suspecte à examiner", delivery_key: SecureRandom.uuid)
    sign_in_browser(admin)
    visit admin_conversations_path(kind: "services")
    expect(page).not_to have_content("Demande suspecte à examiner")
    click_link "Examiner la conversation"
    fill_in "Motif de consultation", with: "Suspicion d’arnaque transmise à l’équipe"
    click_button "Consulter et journaliser"
    expect(page).to have_content("Demande suspecte à examiner")
    expect(message.reload.read_at).to be_nil
    find("summary", text: "Masquer ce message aux membres").click
    fill_in "Motif de modération", with: "Arnaque constatée après examen"
    click_button "Masquer et journaliser"
    expect(page).to have_content("Masqué aux membres")
    expect(message.reload.removed_at).to be_present
    [ 1440, 375 ].each do |width|
      resize_viewport(width)
      expect(page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")).to be(true)
      expect(page).to be_axe_clean.within("#main-content").according_to(:wcag2a, :wcag2aa)
      page.save_screenshot(Rails.root.join("tmp/screenshots/conversation-moderation-#{width}.png"))
    end
  end

  it "simule et publie des récompenses avec des champs lisibles et conserve les anciennes règles" do
    point_rules
    admin = create(:user, :super_admin)
    previous = PointRuleVersion.current("engagement")
    sign_in_browser(admin)
    visit admin_point_rules_path
    fill_in "Nom de cette version", with: "Récompenses de lancement"
    fill_in "Accueil terminé", with: "40"
    fill_in "Parrainage qualifié", with: "20"
    fill_in "Motif du changement", with: "Ajustement validé avec la cliente"
    click_button "Simuler ces règles"
    expect(page).to have_content("Simulation prête")
    expect(page).to have_css("caption", text: "Changements à confirmer")
    resize_viewport(375)
    expect(page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")).to be(true)
    expect(page).to be_axe_clean.within("#main-content").according_to(:wcag2a, :wcag2aa)
    page.save_screenshot(Rails.root.join("tmp/screenshots/point-rules-simulation-375.png"))
    resize_viewport(1440)
    expect(PointRuleVersion.current("engagement")).to eq(previous)
    fill_in "Motif de publication", with: "Montants et plafonds vérifiés"
    click_button "Confirmer et publier ces règles"
    expect(page).to have_content("Nouvelles règles publiées")
    expect(PointRuleVersion.current("engagement").configuration).to include("welcome" => 40, "referral" => 20)
    [ 1440, 375 ].each do |width|
      resize_viewport(width)
      expect(page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")).to be(true)
      expect(page).to be_axe_clean.within("#main-content").according_to(:wcag2a, :wcag2aa)
      page.save_screenshot(Rails.root.join("tmp/screenshots/point-rules-administration-#{width}.png"))
    end
  end

  it "présente les nouvelles cartes et fiches sur mobile et ordinateur puis permet une demande financée" do
    point_rules
    member = create(:profile, display_name: "Alex").user
    provider = create(:profile, display_name: "Camille").user
    listing = create(:listing, user: provider, title: "Un jardin qui reprend vie", description: "Je vous accompagne pour rempoter vos plantes et préparer votre jardin.", exchange_mode: "points", estimated_points: 30, availability: "Le samedi matin", address_line: "ADRESSE PRIVÉE À NE PAS AFFICHER")
    listing.photos.attach(io: File.open(Rails.root.join("app/assets/images/maquette/photo-1581578731548-c64695cc695294a873d9.jpg")), filename: "jardin.jpg", content_type: "image/jpeg")
    create(:listing, title: "Un coup de main pour votre ordinateur", exchange_mode: "gift")
    fund_points(member, 30)
    sign_in_browser(member)
    [ 1440, 768, 375 ].each do |width|
      resize_viewport(width)
      visit listings_path
      expect(page).to have_css(".catalogue-card", count: 2)
      expect(page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")).to be(true)
      expect(page).to be_axe_clean.according_to(:wcag2a, :wcag2aa)
      page.execute_script("document.querySelector('.catalogue-results').scrollIntoView({block:'start'})")
      page.save_screenshot(Rails.root.join("tmp/screenshots/listings-redesign-#{width}.png"))
      visit listing_path(listing)
      expect(page).to have_content("30 PS")
      expect(page).not_to have_content("ADRESSE PRIVÉE")
      expect(page).to have_button("Demander ce service", disabled: false)
      expect(page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")).to be(true)
      expect(page).to be_axe_clean.according_to(:wcag2a, :wcag2aa)
      page.save_screenshot(Rails.root.join("tmp/screenshots/listing-detail-redesign-#{width}.png"))
    end
    click_button "Demander ce service"
    expect(page).to have_content("Conversation privée")
    expect(ServiceRequest.last).to have_attributes(requester: member, provider: provider)
  end
end
