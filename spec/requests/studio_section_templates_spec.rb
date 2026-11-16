require "rails_helper"

RSpec.describe "Bibliothèque de modèles de sections", type: :request do
  let(:admin) { create(:user, :super_admin) }
  let(:document) { { version: 1, html: '<section id="demo" data-studio-block="home-4"><h2 id="titre">Notre collectif</h2><a href="#titre">Lire</a></section>', css: "#titre{font-family:Georgia;font-size:37px}@media(max-width:600px){#titre{font-size:24px}}" } }
  let(:attributes) { { name: "Présentation", description: "Titre et bouton", feature: "chains", document: document } }

  before { login admin }

  def create_template(values = attributes)
    post admin_section_templates_path, params: { section_template: values }, as: :json
  end

  it "conserve les modèles privés, nettoie leur contenu et journalise leur création" do
    create_template(attributes.merge(author_id: create(:user).id, document: document.merge(html: '<section data-studio-block="home-4" data-studio-template-id="99"><h2 onclick="alert(1)">Titre</h2><script>alert(1)</script><div class="ad-grid"><p>Données personnelles</p></div></section>')))
    expect(response).to have_http_status(:ok)
    record = StudioSectionTemplate.last
    expect(record.author).to eq(admin)
    expect(record.document["html"]).to include('data-app-feature="chains"', '<div class="ad-grid"></div>')
    expect(record.document["html"]).not_to include("onclick", "script", "Données personnelles", "data-studio-block", "data-studio-template-id")
    expect(AuditLog.last).to have_attributes(action: "studio_template.created", target: record)
    get admin_section_templates_path
    expect(response.parsed_body["templates"].first).to include("name" => "Présentation", "feature" => "chains", "document" => record.document)
    expect(response.headers["Cache-Control"]).to include("no-store")
    delete destroy_user_session_path
    get admin_section_templates_path
    expect(response).to redirect_to(new_user_session_path)
  end

  it "réserve toutes les opérations au super administrateur" do
    record = StudioSectionTemplate.create!(attributes.merge(author: admin))
    delete destroy_user_session_path
    login create(:user, :admin)
    [ [ :get, admin_section_templates_path ], [ :post, admin_section_templates_path ], [ :patch, admin_section_template_path(record) ], [ :delete, admin_section_template_path(record) ], [ :patch, restore_admin_section_template_path(record) ] ].each do |method, path|
      public_send(method, path, params: { section_template: attributes, lock_version: record.lock_version }, as: :json)
      expect(response).to have_http_status(:forbidden)
    end
    expect(record.reload.name).to eq("Présentation")
  end

  it "modifie le contenu ou les informations sans toucher aux pages et refuse les écritures obsolètes" do
    create_template
    record = StudioSectionTemplate.last
    source = Studio.change!(actor: admin, name: "Page indépendante", settings: {})
    patch admin_section_template_path(record), params: { section_template: { name: "Nouveau modèle", feature: "", lock_version: 0 } }, as: :json
    expect(response).to have_http_status(:ok)
    expect(record.reload.document["html"]).not_to include("data-app-feature")
    expect(record.document["css"]).to eq(document[:css])
    expect { patch admin_section_template_path(record), params: { section_template: { name: "Écriture ancienne", lock_version: 0 } }, as: :json }.not_to change { record.reload.name }
    expect(response).to have_http_status(:unprocessable_content)
    patch admin_section_template_path(record), params: { section_template: { document: document.merge(html: "<section><p>Contenu corrigé</p></section>"), lock_version: record.lock_version } }, as: :json
    expect(response).to have_http_status(:ok)
    expect(record.reload.document["html"]).to include("Contenu corrigé")
    expect(source.reload.settings).to eq({})
    expect(StudioVersion.count).to eq(1)
  end

  it "archive et restaure sans supprimer les données, y compris lorsque le module est désactivé" do
    create_template
    record = StudioSectionTemplate.last
    AppFeatures.change!(key: "chains", enabled: false, actor: admin, reason: "Module en pause", expected: AppFeatures.digest)
    delete admin_section_template_path(record), params: { lock_version: record.lock_version }, as: :json
    expect(response).to have_http_status(:ok)
    expect(record.reload.archived_at).to be_present
    expect(record.document["html"]).to include("Notre collectif")
    get admin_section_templates_path
    expect(response.parsed_body["templates"].first).to include("archived" => true, "document" => nil)
    patch restore_admin_section_template_path(record), params: { lock_version: record.lock_version }, as: :json
    expect(response).to have_http_status(:ok)
    expect(record.reload.archived_at).to be_nil
    expect(response.parsed_body["template"]["document"]["html"]).to include("Notre collectif")
  end

  it "refuse un nom actif déjà pris, une fonctionnalité inconnue et une composition mal formée" do
    create_template
    [ attributes.merge(name: " PRÉSENTATION "), attributes.merge(name: "Autre", feature: "points"), attributes.merge(name: "Autre", document: document.merge(html: "<section>Une</section><section>Deux</section>")), attributes.merge(name: "Autre", document: document.merge(html: '<section><p id="same">A</p><p id="same">B</p></section>')) ].each do |values|
      expect { create_template(values) }.not_to change(StudioSectionTemplate, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  it "ne publie les médias d’un modèle que lorsqu’ils sont présents dans une page publiée et visible" do
    asset = StudioAsset.create!(author: admin)
    SafeImage.attach!(asset.image, Rack::Test::UploadedFile.new(Rails.root.join("app/assets/images/seos-logo.png"), "image/png"))
    html = "<section data-app-feature=\"chains\"><img src=\"#{media_path(asset.image.attachment)}\" alt=\"Notre équipe\"></section>"
    create_template(attributes.merge(document: document.merge(html: html)))
    draft = Studio.change!(actor: admin, name: "Média du modèle", settings: { "site" => { "pages" => { "home" => { "title" => "Accueil", "blocks" => [], "canvas" => { "version" => 1, "html" => html, "css" => "" } } } } })
    delete destroy_user_session_path
    get media_path(asset.image.attachment)
    expect(response).to have_http_status(:not_found)
    %w[validate publish].each { |action| Studio.transition!(version: draft, actor: admin, action: action, reason: "Vérifié") }
    get media_path(asset.image.attachment)
    expect(response).to have_http_status(:ok)
    AppFeatures.change!(key: "chains", enabled: false, actor: admin, reason: "Module en pause", expected: AppFeatures.digest)
    get media_path(asset.image.attachment)
    expect(response).to have_http_status(:not_found)
  end
end
