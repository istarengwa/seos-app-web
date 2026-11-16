require "rails_helper"

RSpec.describe "Contrat des polices du Studio", type: :request do
  let(:admin) { create(:user, :super_admin) }
  let(:source) { Studio.change!(actor: admin, name: "Choix du site", settings: {}) }

  before { login admin }

  it "présente les réglages et conserve les nouvelles polices dans le brouillon du site" do
    get builder_admin_site_path(source)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Créer une section libre", "Style du site", "Police des textes du site", "Taille précise (px)")
    post builder_save_admin_site_path(source), params: { document: { "site" => {}, "tokens" => { "font-body" => "Arial, sans-serif", "font-heading" => "Georgia, serif" } }.to_json, digest: source.digest, page: "home" }, as: :json
    expect(response).to have_http_status(:ok)
    draft = StudioVersion.last
    expect(draft.tokens).to include("font-body" => "Arial, sans-serif", "font-heading" => "Georgia, serif")
    expect(draft.css).to include("--font-body:Arial, sans-serif", "--font-heading:Georgia, serif")
    expect(source.reload.tokens).to eq({})
  end

  it "refuse une police injectée hors du catalogue sans créer de version" do
    source
    expect do
      post builder_save_admin_site_path(source), params: { document: { "site" => {}, "tokens" => { "font-heading" => 'Georgia; color:red; } body { background:url(https://example.test)' } }.to_json, digest: source.digest, page: "home" }, as: :json
    end.not_to change(StudioVersion, :count)
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.fetch("error")).to include("font-heading")
  end
end
