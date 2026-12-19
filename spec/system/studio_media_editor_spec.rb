require "rails_helper"

RSpec.describe "Citations et vidéos Studio", type: :system do
  it "conserve les contenus édités du Studio à l’aperçu puis au site publié et lit effectivement les vidéos" do
    admin = create(:user, :super_admin)
    asset = StudioAsset.create!(author: admin)
    png = ChunkyPNG::Image.new(24, 16, ChunkyPNG::Color.rgb(41, 101, 114))
    asset.image.attach(io: StringIO.new(png.to_blob), filename: "couverture-spec.png", content_type: "image/png")
    poster = media_path(asset.image.attachment)
    author = create(:user)
    member = Testimonial.create!(user: author, status: "published", kind: "video", quote: "Avis d’origine du membre",
      transcript: "Transcription de la vidéo de recette.", display_name_snapshot: "Membre de recette",
      consented_at: Time.current, consent_version: Testimonial::CONSENT_VERSION)
    fixture = Rails.root.join("spec/fixtures/files/testimonial.mp4")
    member.video.attach(io: StringIO.new(File.binread(fixture)), filename: "fixture.mp4", content_type: "video/mp4")
    url = media_path(member.video.attachment)
    home = SiteDesign.home_page.deep_dup
    home["blocks"].select! { |block| %w[home-5 home-6].include?(block["template"]) }
    home.fetch("blocks").find { |block| block["template"] == "home-5" }.fetch("values")["video-url"] = url
    draft = Studio.change!(actor: admin, name: "Recette vidéo Studio", settings: { "site" => { "pages" => { "home" => home } } })

    visit new_user_session_path
    fill_in "E-mail", with: admin.email
    fill_in "Mot de passe", with: "UnMotDePasseSolide!42"
    click_button "Se connecter"
    expect(page).to have_current_path(account_root_path)
    visit builder_admin_site_path(draft, page: "home")

    within_frame(find(".gjs-frame")) do
      expect(page).to have_css(".video-testimonial video[src='#{url}']")
      find(".video-testimonial video").click
    end
    expect(page).to have_field("Adresse de la vidéo", with: url)
    updated_video = "#{url}?edition=studio"
    fill_in "Adresse de la vidéo", with: updated_video
    find("[data-native-video-source]").send_keys(:tab)
    within_frame(find(".gjs-frame")) { find(".testimonial-grid").click }
    fill_in "Citation éditoriale 1", with: "Une nouvelle rencontre racontée par SEOS"
    fill_in "Citation éditoriale 2", with: "Une deuxième citation conservée"
    select "Afficher une courte vidéo", from: "Média à droite"
    fill_in "Adresse directe du MP4 ou WebM", with: url
    select "Image importée ##{asset.id}", from: "Photo ou image de couverture"
    fill_in "Description de l’image", with: "Couverture éditoriale"

    click_button "Vérifier et publier"
    expect(page).to have_css("iframe[title='Résultat de vos modifications']")
    within_frame(find("iframe[title='Résultat de vos modifications']")) do
      expect(page).to have_css(".testimonial-grid", text: "Une nouvelle rencontre racontée par SEOS")
      expect(page).to have_css(".testimonial-grid", text: "Une deuxième citation conservée")
      expect(page).to have_css(".testimonial-grid", text: "Avis d’origine du membre")
      expect(page).to have_css(".testimonial-grid video[poster='#{poster}']")
      expect(page).to have_css(".video-testimonial video[src='#{updated_video}']")
      verify_playback(".video-testimonial video")
      verify_playback(".testimonial-grid video")
    end

    saved = StudioVersion.last
    click_button "Enregistrer et publier"
    expect(page).to have_css("[data-studio-builder]")
    expect(saved.reload.status).to eq("published")
    using_session(:visiteur) do
      visit root_path
      expect(page).to have_css(".testimonial-grid", text: "Une nouvelle rencontre racontée par SEOS")
      expect(page).to have_css(".testimonial-grid", text: "Avis d’origine du membre")
      expect(page).to have_css(".testimonial-grid video[poster='#{poster}']")
      expect(page.evaluate_async_script(<<~JS, poster)).to eq(200)
        const done = arguments[arguments.length - 1];
        fetch(arguments[0]).then(response => done(response.status), () => done(0));
      JS
      expect(page).to have_css(".video-testimonial video[src='#{updated_video}']")
      verify_playback(".video-testimonial video")
      verify_playback(".testimonial-grid video")
    end
    expect(member.reload.quote).to eq("Avis d’origine du membre")
  end

  def verify_playback(selector)
    video = find(selector)
    expect(page.evaluate_async_script(<<~JS, video.native)).to be(true)
      const video = arguments[0];
      const done = arguments[arguments.length - 1];
      const finish = result => { clearInterval(ticker); clearTimeout(timeout); done(result); };
      const ticker = setInterval(() => { if (video.currentTime > 0) finish(video.videoWidth > 0); }, 40);
      const timeout = setTimeout(() => finish(false), 3500);
      video.muted = true;
      video.play().catch(() => finish(false));
    JS
  end
end
