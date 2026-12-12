require "rails_helper"

RSpec.describe "Logos du Studio", type: :request do
  let(:admin) { create(:user, :super_admin) }
  let(:source) { Studio.change!(actor: admin, name: "Identité du site", settings: {}) }

  before { login admin }

  def upload_image(path, type = "image/png")
    post admin_studio_assets_path, params: { image: Rack::Test::UploadedFile.new(path, type) }
  end

  it "importe un logo transparent privé, contrôle l’auteur et journalise l’import" do
    Tempfile.create([ "logo", ".png" ]) do |file|
      Vips::Image.black(24, 12).new_from_image([ 0, 100, 160, 128 ]).write_to_file(file.path)
      upload_image(file.path)
    end
    expect(response).to have_http_status(:created)
    asset = StudioAsset.last
    expect(asset.author).to eq(admin)
    expect(asset.image.blob.content_type).to eq("image/png")
    image = Vips::Image.new_from_buffer(asset.image.download, "")
    expect(image.has_alpha?).to be(true)
    expect(image.getpoint(0, 0).last).to eq(128)
    expect(response.parsed_body).to include("value" => "asset:#{asset.id}", "url" => media_path(asset.image.attachment))
    expect(AuditLog.last).to have_attributes(actor: admin, target: asset, action: "studio_asset.created")
    expect(response.headers["Cache-Control"]).to include("no-store")
    delete destroy_user_session_path
    get media_path(asset.image.attachment)
    expect(response).to have_http_status(:not_found)
  end

  it "refuse un faux fichier image sans créer d’image ni de pièce jointe" do
    Tempfile.create([ "faux-logo", ".png" ]) do |file|
      file.write("<svg onload='alert(1)'></svg>"); file.flush
      expect { upload_image(file.path) }.not_to change(StudioAsset, :count)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["error"]).to include("ne correspond pas")
    end
    post admin_studio_assets_path
    expect(response).to have_http_status(:unprocessable_content)
    expect(ActiveStorage::Attachment.count).to eq(0)
  end

  it "réserve les imports au super administrateur" do
    delete destroy_user_session_path
    login create(:user, :admin)
    expect { upload_image(Rails.root.join("app/assets/images/seos-logo.png")) }.not_to change(StudioAsset, :count)
    expect(response).to have_http_status(:forbidden)
  end

  it "enregistre séparément les logos et ne les rend publics qu’après publication" do
    upload_image(Rails.root.join("app/assets/images/seos-logo.png"))
    asset = StudioAsset.last
    settings = { "site" => { "header" => { "logo" => "asset:#{asset.id}", "alt" => "Notre collectif", "links" => [ { "label" => "Nos annonces", "url" => "/annonces" } ] }, "footer" => { "logo" => "seos-logo.png", "alt" => "SEOS en pied de page", "title" => "Un titre à conserver" } } }
    post builder_save_admin_site_path(source), params: { document: settings.to_json, digest: source.digest, page: "home" }, as: :json
    expect(response).to have_http_status(:ok)
    draft = StudioVersion.last
    expect(draft.site).to include(settings["site"])
    get builder_admin_site_path(draft)
    config = JSON.parse(Nokogiri::HTML5(response.body).at_css("[data-studio-config]").text)
    expect(config["logoImages"]["asset:#{asset.id}"]["url"]).to eq(media_path(asset.image.attachment))
    expect(config["initialHtml"]).to include('data-studio-logo="header"', 'data-studio-logo="footer"')
    delete destroy_user_session_path
    get media_path(asset.image.attachment)
    expect(response).to have_http_status(:not_found)
    %w[validate publish].each { |action| Studio.transition!(version: draft, actor: admin, action: action, reason: "Logos vérifiés") }
    get root_path
    html = Nokogiri::HTML5(response.body)
    expect(html.at_css(".topbar .brand img")["src"]).to eq(media_path(asset.image.attachment))
    expect(html.at_css(".topbar .brand img")["alt"]).to eq("Notre collectif")
    expect(html.at_css(".site-footer-brand img")["alt"]).to eq("SEOS en pied de page")
    expect(html.at_css(".topbar").text).to include("Nos annonces")
    get media_path(asset.image.attachment)
    expect(response).to have_http_status(:ok)
    reset = Studio.change!(actor: admin, name: "Logo d’origine", source: draft, settings: { "site" => settings["site"].merge("header" => { "logo" => "seos-logo.png", "alt" => "SEOS" }) })
    %w[validate publish].each { |action| Studio.transition!(version: reset, actor: admin, action: action, reason: "Retour au logo SEOS") }
    get media_path(asset.image.attachment)
    expect(response).to have_http_status(:not_found)
  end
end
