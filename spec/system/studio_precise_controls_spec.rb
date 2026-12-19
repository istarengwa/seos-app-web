require "rails_helper"

RSpec.describe "Studio : placement, vagues, couleurs exactes et polices locales", type: :system do
  let(:admin) { create(:user, :super_admin) }
  let(:source) do
    html = '<section class="recette-studio"><div class="recette-container"><span class="recette-badge">Aide à la personne</span><h1>Une activité qui remet le lien</h1></div><div class="studio-transition studio-transition--wave recette-wave"><svg viewBox="0 0 1200 120" preserveAspectRatio="none"><path d="M0 40 Q600 100 1200 45 L1200 120 L0 120 Z" fill="#cdae4f"></path></svg></div></section>'
    css = ".recette-studio{padding:22px;min-height:1450px}.recette-container{width:min(580px,100%)}.recette-badge{display:inline-flex;margin-left:12px;padding:8px 14px}"
    Studio.change!(actor: admin, name: "Contrôles de recette", settings: { "site" => { "pages" => { "home" => {
      "title" => "Accueil", "blocks" => [], "canvas" => { "version" => 1, "html" => html, "css" => css }
    } } } })
  end

  before do
    visit new_user_session_path
    fill_in "E-mail", with: admin.email
    fill_in "Mot de passe", with: "UnMotDePasseSolide!42"
    click_button "Se connecter"
    expect(page).to have_current_path(account_root_path)
    visit builder_admin_site_path(source)
    expect(page).to have_css(".gjs-frame")
  end

  it "distingue placement et alignement de texte, sélectionne le parent et remet la mise en page initiale" do
    within_frame(find(".gjs-frame")) { find(".recette-badge").click }
    expect(page).to have_css("[data-studio-placement-target]", text: "Aide à la personne")
    expect(page).to have_select("Alignement du texte")
    initial_offset = badge_offset
    select "Au centre du conteneur", from: "Position horizontale"
    within_frame(find(".gjs-frame")) { expect(page).to have_css(".recette-badge.studio-place-center") }
    expect(badge_offset).to be_within(2).of(0)
    find('[data-simple-style="width"] option[value="50%"]').select_option
    within_frame(find(".gjs-frame")) do
      expect(page.evaluate_script("document.querySelector('.recette-badge').offsetWidth / document.querySelector('.recette-container').offsetWidth")).to be_within(0.02).of(0.5)
    end
    select "Largeur actuelle", from: "Largeur"

    select "Mise en page d’origine", from: "Position horizontale"
    within_frame(find(".gjs-frame")) { expect(page).not_to have_css(".recette-badge.studio-place-center") }
    expect(badge_offset).to be_within(2).of(initial_offset)
    click_button "Sélectionner le conteneur parent"
    expect(page).not_to have_css("[data-studio-placement-target]", text: /\ATexte : Aide à la personne\z/)
    within_frame(find(".gjs-frame")) do
      expect(page.evaluate_script("getComputedStyle(document.documentElement).scrollbarColor")).to include("49, 84, 96")
      expect(page.evaluate_script("document.scrollingElement.scrollHeight > innerHeight")).to be(true)
      find(".recette-badge").click
    end
    select "Au centre du conteneur", from: "Position horizontale"
    page.execute_script("const range = document.querySelector('[data-simple-style=margin-block-end]'); range.value='24'; range.dispatchEvent(new Event('input',{bubbles:true}));")
    within_frame(find(".gjs-frame")) do
      expect(find(".recette-badge").native.css_value("margin-bottom")).to eq("24px")
    end
    click_button "Enregistrer", exact: true
    expect(page).to have_content("Modifications enregistrées")
    saved = StudioVersion.last.site.dig("pages", "home", "canvas")
    expect(saved.fetch("html")).to include("studio-place-center")
    expect(saved.fetch("css")).not_to include("scrollbar-color")
    expect(source.reload.site.dig("pages", "home", "canvas", "html")).not_to include("studio-place-center")
  end

  it "compose deux vagues SVG, applique le doré exact et retrouve les deux couleurs après réouverture" do
    within_frame(find(".gjs-frame")) { find(".recette-wave").click }
    expect(page).to have_select("Composition", selected: "Vague simple")
    select "Double vague", from: "Composition"
    fill_in "studio-wave-color-hex", with: "#0B5E6A"
    fill_in "studio-wave-accent-hex", with: "CDAE4F"
    find("#studio-wave-accent-hex").send_keys(:tab)
    expect(page).to have_field("studio-wave-accent-hex", with: "#CDAE4F")
    within_frame(find(".gjs-frame")) do
      expect(page).to have_css(".recette-wave svg path", count: 2)
      expect(page.evaluate_script("getComputedStyle(document.querySelector('.recette-wave svg path[data-studio-wave-accent]')).fill")).to eq("rgb(205, 174, 79)")
      expect(find(".recette-wave svg path[data-studio-wave-accent]").native.css_value("opacity")).to eq("1")
    end
    select "Vague simple", from: "Composition"
    within_frame(find(".gjs-frame")) { expect(page).not_to have_css(".recette-wave [data-studio-wave-accent]") }
    select "Double vague", from: "Composition"
    within_frame(find(".gjs-frame")) { expect(page).to have_css(".recette-wave svg path", count: 2) }

    click_button "Enregistrer", exact: true
    expect(page).to have_content("Modifications enregistrées")
    visit builder_admin_site_path(StudioVersion.last)
    within_frame(find(".gjs-frame")) { find(".recette-wave").click }
    expect(page).to have_select("Composition", selected: "Double vague")
    expect(page).to have_field("studio-wave-color-hex", with: "#0B5E6A")
    expect(page).to have_field("studio-wave-accent-hex", with: "#CDAE4F")
  end

  it "charge les deux choix de la charte depuis les assets locaux" do
    within_frame(find(".gjs-frame")) { find(".recette-badge").click }
    select "Merriweather", from: "studio-element-font"
    within_frame(find(".gjs-frame")) do
      expect(find(".recette-badge").native.css_value("font-family")).to include("Merriweather")
      expect(page.evaluate_async_script("const done=arguments[arguments.length - 1]; document.fonts.load('400 24px Merriweather','Épreuve').then(fonts=>done(fonts.length)).catch(()=>done(0));")).to be > 0
    end
    find('[data-studio-tab="theme"]').click
    select "Quicksand", from: "Police des textes du site"
    within_frame(find(".gjs-frame")) do
      expect(page.evaluate_async_script("const done=arguments[arguments.length - 1]; document.fonts.load('400 24px Quicksand','Épreuve').then(fonts=>done(fonts.length)).catch(()=>done(0));")).to be > 0
    end
  end

  def badge_offset
    within_frame(find(".gjs-frame")) do
      page.evaluate_script(<<~JS)
        (() => { const el = document.querySelector(".recette-badge"), b = el.getBoundingClientRect(), p = el.parentElement.getBoundingClientRect();
        return b.left + b.width/2 - (p.left + p.width/2); })()
      JS
    end
  end
end
