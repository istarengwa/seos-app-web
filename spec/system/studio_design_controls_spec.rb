require "rails_helper"

RSpec.describe "Couleurs, sections libres et polices du Studio", type: :system do
  let(:admin) { create(:user, :super_admin) }
  let(:source) { Studio.change!(actor: admin, name: "Personnalisation", settings: { "site" => { "pages" => { "home" => { "title" => "Accueil", "blocks" => [ { "id" => "intro", "template" => "text", "values" => { "title" => "Notre collectif", "body" => "Bienvenue chez nous." } } ] } } } }) }

  before do
    visit new_user_session_path
    fill_in "E-mail", with: admin.email
    fill_in "Mot de passe", with: "UnMotDePasseSolide!42"
    click_button "Se connecter"
    expect(page).to have_current_path(account_root_path)
    visit builder_admin_site_path(source)
    expect(page).to have_css(".gjs-frame")
  end

  def open_library
    within(".studio-v2-sidebar-tabs") { click_button "Ajouter" }
  end

  def add_element(kind)
    open_library
    find(".gjs-block[data-block-id='seos-#{kind}'] .visual-template-add").click
  end

  def choose_color(selector, color)
    input = find(selector)
    page.execute_script("arguments[0].value = arguments[1]; arguments[0].dispatchEvent(new Event('input', {bubbles:true}))", input, color)
  end

  def publish_draft
    click_button "Enregistrer", exact: true
    expect(page).to have_css('[data-studio-status]', text: "Modifications enregistrées", visible: :all)
    draft = StudioVersion.last
    %w[validate publish].each { |action| Studio.transition!(version: draft, actor: admin, action: action, reason: "Personnalisation vérifiée") }
    draft
  end

  it "compose une section vide, conserve les choix locaux et publie son apparence" do
    click_button "Créer une section libre"
    within_frame(find(".gjs-frame")) do
      section = find("[data-studio-custom-section]")
      expect(page.evaluate_script("arguments[0].children.length", section)).to eq(0)
    end
    add_element("heading")
    select "Georgia", from: "Police", exact: true
    fill_in "Taille précise (px)", with: "37"
    choose_color('[data-simple-style="color"]', "#ffcc00")
    add_element("paragraph")
    find("[data-section-controls] > summary").click
    select "Bleu principal", from: "Palette du fond"
    within_frame(find(".gjs-frame")) do
      section = find("[data-studio-custom-section]")
      expect(section).to have_css(":scope > h2", text: "Votre nouveau titre")
      expect(section).to have_css(":scope > p")
      expect(section.native.css_value("background-color")).to eq("rgba(0, 73, 97, 1)")
      expect(section.find("h2").native.css_value("font-size")).to eq("37px")
      expect(section.find("h2").native.css_value("font-family")).to include("Georgia")
      expect(section.find("h2").native.css_value("color")).to eq("rgba(255, 204, 0, 1)")
      expect(section.find("p").native.css_value("color")).to eq("rgba(255, 255, 255, 1)")
    end
    draft = publish_draft
    expect(draft.site.dig("pages", "home", "canvas", "html")).to include("data-studio-custom-section")
    visit root_path
    section = find("[data-studio-custom-section]")
    expect(section.find("h2").native.css_value("font-size")).to eq("37px")
    expect(section.find("h2").native.css_value("font-family")).to include("Georgia")
    expect(section.find("p").native.css_value("color")).to eq("rgba(255, 255, 255, 1)")
    expect(%w[none normal]).to include(page.evaluate_script("getComputedStyle(arguments[0], '::before').content", section))
    visit builder_admin_site_path(draft)
    within_frame(find(".gjs-frame")) { find("[data-studio-custom-section] p").click }
    find("[data-section-controls] > summary").click
    select "Fond des pages", from: "Palette du fond"
    within_frame(find(".gjs-frame")) do
      section = find("[data-studio-custom-section]")
      expect(section.find("p").native.css_value("color")).to eq("rgba(23, 57, 71, 1)")
      expect(section.find("h2").native.css_value("color")).to eq("rgba(255, 204, 0, 1)")
      expect(section.find("h2").native.css_value("font-family")).to include("Georgia")
    end
  end

  it "applique les polices du site à toutes les pages sans écraser les choix par élément" do
    click_button "Style du site", exact: true
    select "Verdana", from: "Police des textes du site"
    select "Georgia", from: "Police des titres du site"
    expect(page).to have_css('[data-studio-status][data-state="dirty"]')
    select "La communauté", from: "Page à modifier"
    expect(page).to have_css(".gjs-frame")
    expect(StudioVersion.last.tokens).to include("font-body" => "Verdana, sans-serif", "font-heading" => "Georgia, serif")
    within_frame(find(".gjs-frame")) do
      expect(find("body").native.css_value("font-family")).to include("Verdana")
      title = find("h1")
      expect(title.native.css_value("font-family")).to include("Georgia")
    end
    click_button "Plan de la page", exact: true
    16.times do
      break if page.has_css?('[data-name]', text: /\ATitre : Les petits gestes/, wait: 0)
      first('[data-studio-layers] [data-toggle-open][aria-expanded="false"][tabindex="0"]').click
    end
    find('[data-name]', text: /\ATitre : Les petits gestes/).click
    within(".studio-v2-sidebar-tabs") { click_button "Réglages" }
    select "Courier New", from: "Police", exact: true
    fill_in "Taille précise (px)", with: "41"
    click_button "Style du site", exact: true
    select "Playfair Display", from: "Police des titres du site"
    within_frame(find(".gjs-frame")) do
      expect(find("h1").native.css_value("font-family")).to include("Courier New")
      expect(find("h1").native.css_value("font-size")).to eq("41px")
    end
    [ 1440, 1024 ].each do |width|
      resize_viewport(width)
      expect(page).to be_axe_clean.within(".studio-v2-sidebar").according_to(:wcag2a, :wcag2aa)
      find(".studio-v2-sidebar").native.save_screenshot(Rails.root.join("tmp/screenshots/studio-site-typography-#{width}.png").to_s)
    end
    publish_draft
    visit community_path
    expect(find("body").native.css_value("font-family")).to include("Verdana")
    expect(find("h1").native.css_value("font-family")).to include("Courier New")
    visit root_path
    expect(find("h1").native.css_value("font-family")).to include("Playfair Display")
  end

  it "colore une section existante et raccorde la vague précédente sans retirer ses images" do
    version = Studio.change!(actor: admin, name: "Sections existantes", settings: { "site" => { "pages" => { "home" => SiteDesign.home_page.merge("blocks" => SiteDesign.home_page["blocks"].first(2)) } } })
    visit builder_admin_site_path(version)
    click_button "Plan de la page", exact: true
    find('[data-name]', text: "Présentation d’accueil").click
    within(".studio-v2-sidebar-tabs") { click_button "Réglages" }
    select "Fond des pages", from: "Palette du fond"
    within_frame(find(".gjs-frame")) do
      hero = find(".hero")
      expect(hero.native.css_value("background-image")).to eq("none")
      expect(hero.native.css_value("background-color")).to eq("rgba(251, 250, 244, 1)")
      expect(hero).to have_css("img", minimum: 1, visible: :all)
    end
    click_button "Plan de la page", exact: true
    find('[data-name]', text: "Trois manières de faire circuler l’entraide").click
    within(".studio-v2-sidebar-tabs") { click_button "Réglages" }
    select "Bleu principal", from: "Palette du fond"
    within_frame(find(".gjs-frame")) do
      wave = find("[data-studio-block='home-0'] .hero-organic-cut path:last-child", visible: :all)
      expect(wave.native.css_value("fill")).to eq("rgb(0, 73, 97)")
      section = find("[data-studio-block='home-1']")
      expect(section.find("h2").native.css_value("color")).to eq("rgba(255, 255, 255, 1)")
      section.all(".exchange-card h3,.exchange-card p").each do |copy|
        expect(copy.native.css_value("color")).to eq("rgba(23, 57, 71, 1)")
      end
    end
    page.save_screenshot(Rails.root.join("tmp/screenshots/studio-section-colors.png"))
    expect(page.driver.browser.logs.get(:browser).select { |entry| entry.level == "SEVERE" }).to be_empty
  end

  it "conserve un choix de police fait pendant l’enregistrement puis permet de rétablir la police du site" do
    click_button "Style du site", exact: true
    select "Georgia", from: "Police des textes du site"
    page.execute_script(<<~JS)
      const originalFetch = window.fetch;
      window.fetch = (...args) => originalFetch(...args).then(response => new Promise(resolve => setTimeout(() => resolve(response), 1000)));
    JS
    click_button "Enregistrer", exact: true
    expect(page).to have_button("Enregistrement…", disabled: true)
    select "Verdana", from: "Police des textes du site"
    expect(page).to have_button("Enregistrer", disabled: false)
    expect(page).to have_css('[data-studio-status][data-state="dirty"]')
    click_button "Enregistrer", exact: true
    expect(page).to have_content("Modifications enregistrées")
    expect(StudioVersion.last.tokens["font-body"]).to eq("Verdana, sans-serif")
    within_frame(find(".gjs-frame")) { find("h2", text: "Notre collectif").click }
    select "Georgia", from: "Police", exact: true
    select "Police du site", from: "Police", exact: true
    within_frame(find(".gjs-frame")) do
      expect(find("h2", text: "Notre collectif").native.css_value("font-family")).to include("Playfair Display")
    end
  end
end
