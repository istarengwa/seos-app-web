require "rails_helper"

RSpec.describe "Création et réutilisation de modèles de sections", type: :system do
  let(:admin) { create(:user, :super_admin) }
  let(:source) { Studio.change!(actor: admin, name: "Modèles", settings: { "site" => { "pages" => { "home" => { "title" => "Accueil", "blocks" => [ { "id" => "intro", "template" => "text", "values" => { "title" => "Notre collectif", "body" => "Bienvenue chez nous." } } ] } } } }) }

  before do
    visit new_user_session_path
    fill_in "E-mail", with: admin.email
    fill_in "Mot de passe", with: "UnMotDePasseSolide!42"
    click_button "Se connecter"
    expect(page).to have_current_path(account_root_path)
    visit builder_admin_site_path(source)
    expect(page).to have_css(".gjs-frame")
  end

  def compositions
    within(".studio-v2-sidebar-tabs") { click_button "Ajouter" }
    click_button "Compositions", exact: true
  end

  def add_element(kind)
    within(".studio-v2-sidebar-tabs") { click_button "Ajouter" }
    click_button "Éléments", exact: true
    find(".gjs-block[data-block-id='seos-#{kind}'] .visual-template-add").click
  end

  def save_page
    click_button "Enregistrer", exact: true
    expect(page).to have_content("Modifications enregistrées")
    StudioVersion.last
  end

  it "crée un modèle complet, conserve ses réglages puis gère son cycle de vie sans toucher aux copies" do
    click_button "Créer une section libre"
    add_element("heading")
    select "Georgia", from: "Police", exact: true
    fill_in "Taille précise (px)", with: "37"
    find("[data-section-controls] > summary").click
    select "Bleu principal", from: "Palette du fond"
    click_button "Enregistrer comme modèle"
    within("[data-template-dialog]") do
      fill_in "Nom du modèle", with: "Présentation de notre chaîne"
      fill_in "Description (facultatif)", with: "Une section bleue avec un titre libre"
      select "Chaînes d’entraide", from: "Afficher avec une fonctionnalité"
      expect(page).to be_axe_clean.within("[data-template-dialog]").according_to(:wcag2a, :wcag2aa)
      page.save_screenshot(Rails.root.join("tmp/screenshots/studio-template-create.png"))
      resize_viewport(390)
      expect(page.evaluate_script("(() => { const rect = document.querySelector('[data-template-dialog]').getBoundingClientRect(); return rect.left >= 0 && rect.right <= innerWidth })()")).to be(true)
      expect(page).to be_axe_clean.within("[data-template-dialog]").according_to(:wcag2a, :wcag2aa)
      resize_viewport(1440)
      click_button "Enregistrer le modèle"
    end
    expect(page).not_to have_css("[data-template-dialog][open]")
    record = StudioSectionTemplate.last
    expect(record.document["css"]).to include("37px", "Georgia")
    compositions
    page.save_screenshot(Rails.root.join("tmp/screenshots/studio-template-library.png"))
    2.times do
      find("[data-block-id='seos-custom-#{record.id}'] .visual-template-add").click
      compositions
    end
    within_frame(find(".gjs-frame")) do
      expect(page).to have_css("[data-studio-template-instance]", count: 2)
      copies = all("[data-studio-template-instance]")
      expect(copies.map { |copy| copy[:id] }.uniq.size).to eq(2)
      copies.each do |copy|
        expect(copy["data-app-feature"]).to eq("chains")
        expect(copy.find("h2").native.css_value("font-size")).to eq("37px")
        expect(copy.find("h2").native.css_value("font-family")).to include("Georgia")
        expect(copy.native.css_value("background-color")).to eq("rgba(0, 73, 97, 1)")
      end
      copies.first.find("h2").click
    end
    fill_in "Taille précise (px)", with: "51"
    within_frame(find(".gjs-frame")) do
      expect(all("[data-studio-template-instance] h2").map { |heading| heading.native.css_value("font-size") }).to eq(%w[51px 37px])
    end
    find("[data-section-controls] > summary").click
    click_button "Mettre à jour le modèle d’origine"
    within("[data-template-dialog]") { click_button "Enregistrer le modèle" }
    expect(page).not_to have_css("[data-template-dialog][open]")
    expect(record.reload.document["css"]).to include("51px")
    draft = save_page
    visit builder_admin_site_path(draft)
    compositions
    expect(page).to have_css("[data-block-id='seos-custom-#{record.id}']", text: "Présentation de notre chaîne")
    click_button "Gérer mes modèles"
    within("[data-template-manager]") do
      expect(page).to have_content("Présentation de notre chaîne")
      expect(page).to be_axe_clean.within("[data-template-manager]").according_to(:wcag2a, :wcag2aa)
      page.save_screenshot(Rails.root.join("tmp/screenshots/studio-template-manager.png"))
      click_button "Archiver", exact: true
      expect(page).to have_content("Aucun modèle enregistré")
      click_button "Archivés", exact: true
      click_button "Restaurer", exact: true
      click_button "Disponibles", exact: true
      click_button "Nom et fonctionnalité", exact: true
    end
    within("[data-template-dialog]") do
      fill_in "Nom du modèle", with: "Notre modèle réutilisable"
      click_button "Enregistrer le modèle"
    end
    within("[data-template-manager]") do
      expect(page).to have_content("Notre modèle réutilisable")
      find("[data-template-manager-close]").click
    end
    %w[validate publish].each { |action| Studio.transition!(version: draft, actor: admin, action: action, reason: "Modèles vérifiés") }
    visit root_path
    expect(page).to have_css("[data-studio-template-instance]", count: 2)
    expect(all("[data-studio-template-instance] h2").map { |heading| heading.native.css_value("font-size") }).to eq(%w[51px 37px])
    AppFeatures.change!(actor: admin, key: "chains", enabled: false, expected: AppFeatures.digest, reason: "Pause")
    visit root_path
    expect(page).not_to have_css("[data-studio-template-instance]", visible: :all)
    expect(record.reload.document["html"]).to include("Votre nouveau titre")
    visit builder_admin_site_path(draft)
    within_frame(find(".gjs-frame")) { expect(page).to have_css("[data-studio-template-instance][data-app-feature-disabled]", count: 2) }
    expect(page.driver.browser.logs.get(:browser).select { |entry| entry.level == "SEVERE" }).to be_empty
  end

  it "isole les styles, ancres, animations et tailles d’écran de chaque copie" do
    record = StudioSectionTemplate.create!(author: admin, name: "Section responsive", document: {
      "version" => 1, "html" => '<section id="modele" data-studio-custom-section="true"><h2 id="titre" class="copy-heading">Titre adaptatif</h2><a href="#titre" aria-describedby="titre">En savoir plus</a></section>',
      "css" => 'h2{color:rgb(120,0,0)}#titre{font-size:38px;animation:float-demo 3s infinite}@media(max-width:600px){#titre{font-size:22px}}@keyframes float-demo{from{opacity:.5}to{opacity:1}}'
    })
    compositions
    2.times do
      find("[data-block-id='seos-custom-#{record.id}'] .visual-template-add").click
      compositions
    end
    within_frame(find(".gjs-frame")) do
      copies = all("[data-studio-template-instance]")
      copies.each do |copy|
        heading = copy.find("h2")
        expect(copy.find("a")[:href]).to end_with("##{heading[:id]}")
        expect(copy.find("a")["aria-describedby"]).to eq(heading[:id])
        expect(heading.native.css_value("font-size")).to eq("38px")
      end
      expect(copies.map { |copy| copy.find("h2").native.css_value("animation-name") }.uniq.size).to eq(2)
      expect(find("h2", text: "Notre collectif").native.css_value("color")).not_to eq("rgba(120, 0, 0, 1)")
    end
    click_button "Téléphone", exact: true
    within_frame(find(".gjs-frame")) do
      expect(page).to have_css("[data-studio-template-instance] h2", count: 2, style: { "font-size" => "22px" })
    end
    draft = save_page
    visit builder_admin_site_path(draft)
    click_button "Téléphone", exact: true
    within_frame(find(".gjs-frame")) do
      expect(page).to have_css("[data-studio-template-instance]", count: 2)
      expect(page).to have_css("[data-studio-template-instance] h2", count: 2, style: { "font-size" => "22px" })
    end
  end

  it "transforme une composition existante avec sa photo et sa vague en modèle réutilisable par glisser-déposer" do
    version = Studio.change!(actor: admin, name: "Composition existante", settings: { "site" => { "pages" => { "home" => SiteDesign.home_page.merge("blocks" => SiteDesign.home_page["blocks"].first(1)) } } })
    visit builder_admin_site_path(version)
    click_button "Plan de la page", exact: true
    find('[data-name]', text: "Présentation d’accueil").click
    within(".studio-v2-sidebar-tabs") { click_button "Réglages" }
    click_button "Enregistrer comme modèle"
    within("[data-template-dialog]") do
      fill_in "Nom du modèle", with: "Notre accueil réutilisable"
      select "Associations", from: "Afficher avec une fonctionnalité"
      click_button "Enregistrer le modèle"
    end
    expect(page).not_to have_css("[data-template-dialog][open]")
    record = StudioSectionTemplate.last
    expect(record.document["html"]).to include("<img", "<svg", "<path")
    compositions
    block = find("[data-block-id='seos-custom-#{record.id}']")
    block.scroll_to(:center)
    frame = find(".gjs-frame")
    position = page.evaluate_script("(element => { const rect = element.getBoundingClientRect(); return [Math.round(rect.x + rect.width / 2), Math.round(rect.y + 180)] })(arguments[0])", frame)
    page.driver.browser.action.move_to(block.native).click_and_hold.pause(duration: 0.3).move_to_location(*position).pause(duration: 0.5).release.perform
    within_frame(frame) do
      expect(page).to have_css("[data-studio-template-instance]", count: 1)
      copy = find("[data-studio-template-instance]")
      expect(copy).to have_css("img", minimum: 1, visible: :all)
      expect(copy).to have_css("svg path", minimum: 1, visible: :all)
      expect(copy["data-app-feature"]).to eq("associations")
    end
    draft = save_page
    expect(draft.site.dig("pages", "home", "canvas", "html")).to include("data-studio-template-instance")
  end
end
