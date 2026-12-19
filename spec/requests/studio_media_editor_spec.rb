require "rails_helper"

RSpec.describe "Lecteurs vidéo du Studio", type: :request do
  let(:admin) { create(:user, :super_admin) }
  let(:fixture) { Rails.root.join("spec/fixtures/files/testimonial.mp4") }

  def clip(status)
    author = create(:user)
    item = Testimonial.create!(user: author, status: status, kind: "video", quote: "Un avis publié intègre",
      transcript: "Transcription de la vidéo de recette.", display_name_snapshot: "Membre de recette",
      consented_at: Time.current, consent_version: Testimonial::CONSENT_VERSION)
    item.video.attach(io: StringIO.new(File.binread(fixture)), filename: "fixture.mp4", content_type: "video/mp4")
    item
  end

  it "reconnaît un StudioAsset importé sans accepter un faux identifiant ni un antislash dans une URL" do
    asset = StudioAsset.create!(author: admin)
    png = ChunkyPNG::Image.new(10, 10, ChunkyPNG::Color.rgb(41, 101, 114))
    asset.image.attach(io: StringIO.new(png.to_blob), filename: "poster-spec.png", content_type: "image/png")

    expect(StudioMediaFields.image_reference("asset:#{asset.id}")).to eq("asset:#{asset.id}")
    expect(StudioMediaFields.image_reference("asset:#{asset.id}/autre")).to be_nil
    expect(StudioMediaFields.image_reference("asset:#{asset.id + 100_000}")).to be_nil
    expect(StudioMediaFields.video_url("https://medias.example.org/clip.mp4")).to eq("https://medias.example.org/clip.mp4")
    expect(StudioMediaFields.video_url("/medias/12")).to eq("/medias/12")
    expect(StudioMediaFields.video_url("https://medias.example.org/" + 92.chr + "clip.mp4")).to be_nil
    expect(StudioMediaFields.video_url("/" + 92.chr + "example.org/clip.mp4")).to be_nil
  end

  it "sert les plages d’une vidéo publique, sans ouvrir l’accès à une vidéo non publiée" do
    item = clip("published")
    get media_path(item.video.attachment), headers: { "Range" => "bytes=0-31" }
    expect(response).to have_http_status(:partial_content)
    expect(response.media_type).to eq("video/mp4")
    expect(response.headers["Accept-Ranges"]).to eq("bytes")
    expect(response.headers["Content-Range"]).to eq("bytes 0-31/#{File.size(fixture)}")
    expect(response.body.b).to eq(File.binread(fixture, 32))
    get media_path(item.video.attachment), headers: { "Range" => "bytes=99999-" }
    expect(response).to have_http_status(:range_not_satisfiable)
    expect(response.headers["Content-Range"]).to eq("bytes */#{File.size(fixture)}")

    hidden = clip("submitted")
    get media_path(hidden.video.attachment), headers: { "Range" => "bytes=0-31" }
    expect(response).to have_http_status(:not_found)
  end

  it "rétablit la source d’origine pour un ancien canevas dont le lecteur a perdu son URL" do
    item = clip("published")
    url = media_path(item.video.attachment)
    home = SiteDesign.home_page.deep_dup
    home.fetch("blocks").find { |block| block["template"] == "home-5" }.fetch("values")["video-url"] = url
    home["canvas"] = { "version" => 1, "html" => '<section><div class="video-testimonial"><video controls></video></div></section>', "css" => "" }
    draft = Studio.change!(actor: admin, name: "Ancien brouillon vidéo", settings: { "site" => { "pages" => { "home" => home } } })
    login admin
    get preview_admin_studio_path(draft, page: "home", canvas: "1")
    expect(response).to have_http_status(:ok)
    expect(Nokogiri::HTML5(response.body).at_css(".video-testimonial video")["src"]).to eq(url)
  end

  it "repasse l’URL enregistrée dans le lecteur natif mais n’autorise pas des iframes arbitraires" do
    raw = '<div><video data-studio-video-src="/medias/12"><source src="javascript:alert(1)"></video><iframe src="https://example.org"></iframe></div>'
    clean = Nokogiri::HTML5.fragment(SiteCanvasDocument.sanitize_html(raw))
    expect(clean.at_css("video")["src"]).to eq("/medias/12")
    expect(clean.css("source,iframe")).to be_empty
  end
end
