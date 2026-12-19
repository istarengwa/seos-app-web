require "rails_helper"

RSpec.describe "Interactions des pages historiques SEOS", type: :system do
  let!(:admin) { create(:user, :super_admin) }
  let!(:live) do
    StudioVersion.create!(author: admin, status: "published", published_at: 1.day.ago,
      name: "Site de recette", settings: { "site" => { "pages" => { "home" => SiteDesign.home_page } } })
  end
  let!(:draft) do
    plan = LegacyStudioPages202612.call
    completed = LegacyStudioPages202612.call(apply: true, source_id: plan.source_id, source_digest: plan.source_digest)
    StudioVersion.find(completed.draft_id)
  end

  before do
    visit new_user_session_path
    fill_in "E-mail", with: admin.email
    fill_in "Mot de passe", with: "UnMotDePasseSolide!42"
    click_button "Se connecter"
    expect(page).to have_current_path(account_root_path)
  end

  def exercise_accordions(slug, count)
    within(%([data-seos-legacy="#{slug}"])) do
      expect(page).to have_css("details > summary", count:)
      (0...count).each do |i|
        section = all("details")[i]
        summary = section.find("summary")
        expect(page.evaluate_script("arguments[0].open", section)).to be(false)
        summary.click
        expect(page.evaluate_script("arguments[0].open", section)).to be(true)
        summary.send_keys(:enter)
        expect(page.evaluate_script("arguments[0].open", section)).to be(false)
      end
    end
  end

  it "déplie une réponse pour l’éditer sans modifier ni publier le document" do
    visit builder_admin_site_path(draft, page: "service-exchanges")
    within_frame(find(".gjs-frame")) do
      find('[data-seos-legacy="service-exchanges"] details summary', match: :first).click
    end
    expect(find("[data-studio-selection-name]").text).to start_with("Question :")
    click_button "Déplier la réponse"
    within_frame(find(".gjs-frame")) do
      expect(page).to have_css('[data-seos-legacy="service-exchanges"] details[open] .exchanges-faq__answer', count: 1)
    end
    expect(page).to have_css('[data-studio-status][data-state="saved"]')
    click_button "Replier la réponse"
    within_frame(find(".gjs-frame")) do
      expect(page).not_to have_css('[data-seos-legacy="service-exchanges"] details[open]')
    end
    target = window_opened_by { click_link "Tester le brouillon", exact: true }
    within_window(target) do
      expect(page).to have_current_path(preview_admin_studio_path(draft, page: "service-exchanges", canvas: "1"))
      exercise_accordions("service-exchanges", 7)
    end
    expect(StudioVersion.last.id).to eq(draft.id)
    expect(StudioVersion.current.id).to eq(live.id)
  end

  it "fait fonctionner au clic et au clavier les 33 questions de l'aperçu et du site public" do
    counts = { "faq" => 16, "service-exchanges" => 7, "service-points" => 10 }
    counts.each do |slug, count|
      visit preview_admin_studio_path(draft, canvas: "1", page: slug)
      exercise_accordions(slug, count)
    end
    Studio.publish_from_review!(version: draft, actor: admin, digest: draft.digest, live_id: live.id)
    counts.each do |slug, count|
      visit "/#{slug}"
      exercise_accordions(slug, count)
    end
  end

  it "ajoute une nouvelle question-réponse, l’enregistre et l’essaie dans le vrai aperçu" do
    visit builder_admin_site_path(draft, page: "faq")
    expect(page).to have_css(".gjs-frame")
    find('[data-studio-tab="library"]').click
    find('[data-block-id="seos-accordion"] .visual-template-add').click
    expect(page).to have_css("[data-studio-accordion-fields]", visible: true)
    fill_in "Question", with: "Les entraides fonctionnent-elles aussi le samedi ?"
    fill_in "Réponse", with: "Oui, selon les disponibilités.\nContactez votre partenaire."
    click_button "Enregistrer", exact: true
    expect(page).to have_content("Modifications enregistrées")
    saved = StudioVersion.last
    expect(saved).not_to eq(draft)
    node = Nokogiri::HTML5.fragment(saved.site.dig("pages", "faq", "canvas", "html")).at_css('details[data-studio-faq="true"]')
    expect(node.at_css("summary").text).to eq("Les entraides fonctionnent-elles aussi le samedi ?")
    expect(node.css("p").map(&:text)).to eq([ "Oui, selon les disponibilités.", "Contactez votre partenaire." ])
    expect(node["open"]).to be_nil
    visit builder_admin_site_path(saved, page: "faq")
    within_frame(find(".gjs-frame")) do
      find('details[data-studio-faq] > summary', text: "Les entraides fonctionnent-elles aussi le samedi ?").click
    end
    expect(page).to have_field("Question", with: "Les entraides fonctionnent-elles aussi le samedi ?")
    target = window_opened_by { click_link "Tester le brouillon", exact: true }
    within_window(target) do
      section = find("details[data-studio-faq]")
      summary = section.find("summary")
      summary.send_keys(:enter)
      expect(section).to have_text("Contactez votre partenaire.")
      summary.send_keys(:enter)
      expect(section).not_to have_text("Contactez votre partenaire.")
    end
    expect(StudioVersion.current.id).to eq(live.id)
  end

  it "conserve les textes archivés des 33 réponses historiques à l’exception du lien guide corrigé" do
    [ [ "faq", 16 ], [ "service-exchanges", 7 ], [ "service-points", 10 ] ].each do |slug, count|
      original = JSON.parse(File.read(Rails.root.join("db/data/seos_legacy_202612/#{slug}.json"))).dig("canvas", "html")
      archive = Nokogiri::HTML5.fragment(original).css("details")
      visit preview_admin_studio_path(draft, canvas: "1", page: slug)
      preview = Nokogiri::HTML5(page.html).css(%([data-seos-legacy="#{slug}"] details))
      expect(archive.length).to eq(count)
      expect(preview.length).to eq(count)
      archive.zip(preview).each do |previous, current|
        expect(current.at_css("summary").text.squish).to eq(previous.at_css("summary").text.squish)
        [ previous, current ].each { |item| item.at_css("summary").remove }
        expect(current.text.squish).not_to be_empty
        next if previous.at_css('a[href="/#presentation"]') && slug == "service-exchanges"
        before_nodes = previous.css("p, li").map { |node| node.text.squish }.reject(&:empty?)
        after_nodes = current.css("p, li").map { |node| node.text.squish }.reject(&:empty?)
        expect(after_nodes).to eq(before_nodes), "Archive differs (#{slug}, question #{archive.to_a.index(previous) + 1}): #{(after_nodes - before_nodes).inspect} != #{(before_nodes - after_nodes).inspect}"
      end
    end
  end

  it "renvoie vers le vrai formulaire d'annonce sans créer ni publier d'annonce" do
    visit preview_admin_studio_path(draft, canvas: "1", page: "service-exchanges")
    find("summary", text: "Comment publier une annonce ?").click
    expect(page).to have_link("Commencer une annonce", href: new_account_listing_path)
    expect { click_link "Commencer une annonce"; expect(page).to have_current_path(new_account_listing_path) }.not_to change(Listing, :count)
    expect(page).to have_content("Intention")
    expect(draft.reload.site.dig("pages", "service-exchanges", "canvas", "html")).to include("Consulter le guide")
  end
end
