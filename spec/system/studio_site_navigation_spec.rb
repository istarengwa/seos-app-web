require "rails_helper"

RSpec.describe "Navigation du site dans Studio", type: :system do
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

  it "configure un menu réel et son pied de page, sans changer le site avant publication" do
    visit new_user_session_path
    fill_in "E-mail", with: admin.email
    fill_in "Mot de passe", with: "UnMotDePasseSolide!42"
    click_button "Se connecter"
    expect(page).to have_current_path(account_root_path)
    visit builder_admin_site_path(draft)
    expect(page).to have_css(".gjs-frame")
    click_button "Navigation du site", exact: true
    within('[data-navigation-content="header"]') do
      group = find('[data-nav-entry="4"]', match: :first)
      within(group) do
        expect(page).to have_field("Nom du groupe", with: "Échanger")
        find("summary", text: "Sous-liens (4)").click
        find('button[aria-label="Descendre : Dons"]').click
      end
      within(find('[data-nav-entry="4-1"]')) { fill_in "Libellé du lien", with: "Dons solidaires" }
      click_button "Ajouter un menu déroulant"
      within(find('[data-nav-entry="6"]')) do
        fill_in "Nom du groupe", with: "Liens pratiques"
        find('select option[value="/faq"]').select_option
      end
    end
    within_frame(find(".gjs-frame")) do
      expect(page).to have_css('[data-site-navigation-links="desktop"] summary', text: "Liens pratiques")
      expect(page).to have_css('[data-site-navigation-links="desktop"] a[href="/gift"]', text: "Dons solidaires", visible: :all)
    end
    click_button "Pied de page", exact: true
    within('[data-navigation-content="footer"]') do
      click_button "Ajouter un lien", exact: true
      within(all("[data-nav-entry]", visible: true).last) { fill_in "Libellé du lien", with: "Retour à SEOS" }
    end
    click_button "Enregistrer", exact: true
    expect(page).to have_content("Modifications enregistrées")
    saved = StudioVersion.last
    expect(saved.chrome("header").fetch("links").last).to eq(SiteNavigation.group("Liens pratiques", [ SiteNavigation.link(saved.site.dig("pages", "faq", "title"), "/faq") ]))
    expect(saved.chrome("footer").fetch("links").last).to eq(SiteNavigation.link("Retour à SEOS", "/"))
    expect(StudioVersion.current.id).to eq(live.id)
    expect(draft.reload.chrome("header").fetch("links")[4].fetch("children").first).to eq(SiteNavigation.link("Dons", "/gift"))
    visit root_path
    expect(page).not_to have_css("header summary", text: "Liens pratiques")
    expect(page).not_to have_link("Dons solidaires")

    # Publication effectuée uniquement dans cette base éphémère de test.
    Studio.publish_from_review!(version: saved, actor: admin, digest: saved.digest, live_id: live.id)
    browser = page.driver.browser
    browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 1440, height: 1000, deviceScaleFactor: 1, mobile: false)
    visit root_path
    within(".nav-links") do
      find("summary", text: "Échanger").send_keys(:enter)
      expect(page).to have_link("Dons solidaires", href: "/gift")
      find_link("Dons solidaires").send_keys(:escape)
      expect(page).not_to have_link("Dons solidaires", href: "/gift")
      expect(page.evaluate_script("document.activeElement.textContent.trim()")).to eq("Échanger")
    end
    expect(page).to have_css('footer a[href="/gift"]', text: "Dons")
    browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 900, deviceScaleFactor: 1, mobile: true)
    visit root_path
    within(".mobile-navigation") do
      find("summary", text: "Menu", exact_text: true).click
      find("summary", text: "Échanger").click
      find_link("Dons solidaires").send_keys(:escape)
      expect(page).not_to have_link("Dons solidaires")
      expect(page).to have_css("summary", text: "Échanger")
      find("summary", text: "Échanger").click
      click_link "Dons solidaires"
    end
    expect(page).to have_current_path("/gift")
  ensure
    browser&.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end
end
