require "rails_helper"

RSpec.describe "Personnalisation des logos dans le Studio", type: :system do
  let(:admin) { create(:user, :super_admin) }
  let(:source) { Studio.change!(actor: admin, name: "Logos", settings: { "site" => { "footer" => { "title" => "Présentation à conserver" } } }) }
  let!(:existing_asset) do
    asset = StudioAsset.create!(author: admin)
    SafeImage.attach!(asset.image, Rack::Test::UploadedFile.new(Rails.root.join("app/assets/images/seos-logo.png"), "image/png"))
    asset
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

  def save_draft
    click_button "Enregistrer", exact: true
    expect(page).to have_css("[data-studio-status]", text: "Modifications enregistrées", visible: :all)
    StudioVersion.last
  end

  it "importe un logo transparent, conserve deux logos différents et les publie sur toutes les pages" do
    click_button "Style du site", exact: true
    select "Image importée ##{existing_asset.id}", from: "Image du logo de pied de page"
    fill_in "Description du logo de pied de page", with: "Notre pied de page"
    Tempfile.create([ "logo-transparent", ".png" ]) do |file|
      Vips::Image.black(240, 100).new_from_image([ 0, 146, 197, 140 ]).write_to_file(file.path)
      page.execute_script(<<~JS)
        const originalFetch = window.fetch;
        const uploadGate = new Promise(resolve => { window.releaseLogoUpload = resolve });
        window.fetch = (...args) => String(args[0]).includes('medias-studio') ? Promise.all([originalFetch(...args), uploadGate]).then(([response]) => response) : originalFetch(...args);
      JS
      attach_file "Importer un logo de navigation", file.path, make_visible: true
      expect(page).to have_button("Enregistrer", exact: true, disabled: true)
      expect(page).to have_select("Page à modifier", disabled: true)
      page.execute_script("window.releaseLogoUpload()")
      expect(page).to have_css('[data-site-logo-status="header"]', text: "Logo importé")
    end
    imported = StudioAsset.last
    expect(imported.id).not_to eq(existing_asset.id)
    fill_in "Description du logo de navigation", with: "Notre nouveau logo"
    expect(page).to have_css('[data-studio-status][data-state="dirty"]')
    [ 1440, 1024 ].each do |width|
      resize_viewport(width)
      expect(page).to be_axe_clean.within(".studio-v2-sidebar").according_to(:wcag2a, :wcag2aa)
      find('[data-site-logo-card="header"]').native.save_screenshot(Rails.root.join("tmp/screenshots/studio-logo-controls-#{width}.png").to_s)
    end
    select "La communauté", from: "Page à modifier"
    expect(page).to have_css(".gjs-frame")
    draft = StudioVersion.last
    expect(draft.site["header"]).to include("logo" => "asset:#{imported.id}", "alt" => "Notre nouveau logo")
    expect(draft.site["footer"]).to include("logo" => "asset:#{existing_asset.id}", "alt" => "Notre pied de page", "title" => "Présentation à conserver")
    within_frame(find(".gjs-frame")) do
      expect(find('[data-studio-logo="header"]', visible: :all)[:src]).to end_with(media_path(imported.image.attachment))
      expect(find('[data-studio-logo="footer"]', visible: :all)[:src]).to end_with(media_path(existing_asset.image.attachment))
    end
    %w[validate publish].each { |action| Studio.transition!(version: draft, actor: admin, action: action, reason: "Identité vérifiée") }
    [ root_path, community_path ].each do |path|
      visit path
      expect(find(".topbar .brand img")[:src]).to end_with(media_path(imported.image.attachment))
      expect(find(".site-footer-brand img", visible: :all)[:src]).to end_with(media_path(existing_asset.image.attachment))
    end
    visit builder_admin_site_path(draft)
    click_button "Style du site", exact: true
    within('[data-site-logo-card="footer"]') { click_button "Rétablir le logo SEOS" }
    reset = save_draft
    expect(reset.site["footer"]).to include("logo" => "seos-logo.png", "alt" => "SEOS", "title" => "Présentation à conserver")
    expect(reset.site["header"]["logo"]).to eq("asset:#{imported.id}")
    expect(page.driver.browser.logs.get(:browser).select { |entry| entry.level == "SEVERE" }).to be_empty
  end

  it "ouvre les réglages en cliquant sur un logo et conserve une modification faite pendant l’enregistrement" do
    within_frame(find(".gjs-frame")) { find('[data-studio-logo="header"]').click }
    expect(page).to have_css('[data-studio-panel="theme"]', visible: true)
    select "Image importée ##{existing_asset.id}", from: "Image du logo de navigation"
    page.execute_script(<<~JS)
      const originalFetch = window.fetch;
      window.fetch = (...args) => originalFetch(...args).then(response => new Promise(resolve => setTimeout(() => resolve(response), 800)));
    JS
    click_button "Enregistrer", exact: true
    expect(page).to have_button("Enregistrement…", disabled: true)
    fill_in "Description du logo de navigation", with: "Modifié pendant la sauvegarde"
    expect(page).to have_button("Enregistrer", exact: true, disabled: false)
    expect(page).to have_css('[data-studio-status][data-state="dirty"]')
    draft = save_draft
    expect(draft.site["header"]["alt"]).to eq("Modifié pendant la sauvegarde")
    Tempfile.create([ "faux-logo", ".png" ]) do |file|
      file.write("Ce fichier ne contient pas une image"); file.flush
      attach_file "Importer un logo de navigation", file.path, make_visible: true
      expect(page).to have_css('[data-site-logo-status="header"][data-state="error"]', text: "ne correspond pas")
    end
    expect(page).to have_button("Enregistrer", exact: true, disabled: false)
    expect(find('[data-site-logo="header"]').value).to eq("asset:#{existing_asset.id}")
    expect(StudioAsset.count).to eq(1)
  end
end
