require "rails_helper"

RSpec.describe LegacyStudioPages202612, type: :request do
  let!(:admin) { create(:user, :super_admin) }
  let!(:another_admin) { create(:user, :admin) }
  let!(:member) { create(:user) }
  let(:home) do
    { "title" => "L’accueil déjà retouché", "blocks" => [ { "id" => "custom-client-home", "template" => "text", "values" => { "title" => "Témoin visuel", "body" => "Témoin opaque d’une page de la cliente." } } ] }
  end
  let!(:live) do
    StudioVersion.create!(author: admin, name: "Version publique", status: "published", published_at: 1.day.ago,
      settings: { "site" => { "pages" => { "home" => home.deep_merge("title" => "Accueil en production") } } })
  end
  let!(:preceding) do
    StudioVersion.create!(author: admin, name: "Autre brouillon", status: "draft",
      settings: { "site" => { "pages" => { "home" => home.deep_merge("title" => "Autre accueil") } } })
  end
  let!(:draft) do
    StudioVersion.create!(author: admin, name: "Brouillon de la cliente", status: "draft",
      settings: { "site" => { "pages" => { "home" => home, "communaute" => SiteDesign.community_page },
        "header" => { "logo" => "seos-logo.png", "alt" => "Logo déjà choisi par la cliente" } },
        "tokens" => { "deep" => "#004861" } })
  end

  def before_import
    {
      users: User.order(:id).map { |user| [ user.id, user.role, user.email, user.updated_at ] },
      versions: [ live, preceding, draft ].map { |item| [ item.reload.id, item.digest, item.status, item.updated_at ] },
      content: ContentVersion.order(:id).map { |item| [ item.id, item.version, item.updated_at ] }
    }
  end

  it "simule sans écriture ; ajoute six pages privées sans changer les autres tables ni l’accueil" do
    existing = before_import
    home_bytes = draft.site.fetch("pages").fetch("home").to_json
    count, audit_count = StudioVersion.count, AuditLog.count
    plan = described_class.call
    expect(plan.status).to eq(:ready)
    expect(plan.source_id).to eq(draft.id)
    expect(plan.slugs).to eq(described_class::SLUGS)
    expect([ StudioVersion.count, AuditLog.count ]).to eq([ count, audit_count ])
    result = described_class.call(apply: true, source_id: plan.source_id, source_digest: plan.source_digest)
    expect(result.status).to eq(:imported), result.to_h.inspect
    expect([ StudioVersion.count, AuditLog.count ]).to eq([ count + 1, audit_count + 1 ])
    expect(before_import).to eq(existing)
    proposal = StudioVersion.find(result.draft_id)
    expect(proposal.site.fetch("pages").fetch("home").to_json).to eq(home_bytes)
    expect(proposal.site.fetch("pages").except(*described_class::SLUGS)).to eq(draft.site.fetch("pages"))
    expect(proposal.site.except("pages", "header", "footer")).to eq(draft.site.except("pages", "header", "footer"))
    expect(proposal.site.fetch("header").except("links")).to eq(draft.site.fetch("header"))
    groups = proposal.chrome("header").fetch("links").select { |entry| SiteNavigation.group?(entry) }
    expect(groups.map { |group| group.fetch("label") }).to eq([ "Échanger", "À propos" ])
    expect(groups.first.fetch("children").map { |link| link.fetch("url") }).to eq(%w[/gift /service-exchanges /service-points /professional-exchanges])
    expect(proposal.chrome("header").fetch("links").first(4)).to eq(draft.chrome("header").fetch("links"))
    expect(SiteNavigation.leaves(SiteNavigation.footer(proposal.chrome("footer"))).map { |link| link.fetch("url") }).to include(*described_class::SLUGS.map { |slug| "/#{slug}" })
    expect(proposal.settings.except("site")).to eq(draft.settings.except("site"))
    expect(StudioVersion.current.id).to eq(live.id)
    expect(proposal.status).to eq("draft")
    expect(Studio.review_errors(proposal)).to be_empty
    expect(described_class.call(apply: true).status).to eq(:already_imported)
    expect([ StudioVersion.count, AuditLog.count ]).to eq([ count + 1, audit_count + 1 ])
    expect(before_import).to eq(existing)
  end

  it "ajoute seulement la navigation à un ancien import et ne modifie aucun brouillon existant" do
    pages = described_class::SLUGS.to_h { |slug| [ slug, home.deep_merge("title" => "Page déjà retouchée : #{slug}") ] }
    prior = StudioVersion.create!(author: admin, status: "draft", name: "Ancien import déjà relu",
      settings: draft.settings.deep_merge("site" => { "pages" => pages, "header" => {
        "links" => [ { "label" => "Mon accueil", "url" => "/" }, SiteNavigation.group("Échanger", [ SiteNavigation.link("Mes dons", "/pages/gift") ]) ]
      } }))
    AuditLog.create!(actor: admin, action: described_class::ACTION, target: prior, reason: "Ancienne recette", metadata: { "from" => draft.id })
    before = prior.settings.deep_dup
    expect(described_class.call(apply: true).status).to eq(:skipped)
    plan = described_class.call(source_id: prior.id, source_digest: prior.digest)
    expect(plan.status).to eq(:ready)
    result = described_class.call(apply: true, source_id: prior.id, source_digest: prior.digest)
    expect(result.status).to eq(:imported), result.to_h.inspect
    output = StudioVersion.find(result.draft_id)
    expect(output.site.fetch("pages")).to eq(prior.site.fetch("pages"))
    expect(output.chrome("header").fetch("links").first).to eq(SiteNavigation.link("Mon accueil", "/"))
    expect(output.chrome("header").fetch("links")[1].fetch("children").map { |entry| entry["url"] }).to eq(%w[/pages/gift /service-exchanges /service-points /professional-exchanges])
    expect(prior.reload.settings).to eq(before)
    expect(StudioVersion.current.id).to eq(live.id)
    expect { expect(described_class.call(apply: true).draft_id).to eq(output.id) }.not_to change(StudioVersion, :count)
  end

  it "ne remplace pas un seul de six slugs personnalisé même dans un autre brouillon" do
    preceding.update!(settings: preceding.settings.deep_merge("site" => { "pages" => { "faq" => home } }))
    before = before_import
    expect { @result = described_class.call(apply: true) }.to change(StudioVersion, :count).by(0)
    expect(@result.status).to eq(:conflict)
    expect(@result.slugs).to eq([ "faq" ])
    expect(before_import).to eq(before)
    expect(AuditLog.find_by(action: described_class::ACTION)).to be_nil
  end

  it "respecte les suppressions volontaires et un pin devenu obsolète" do
    plan = described_class.call
    draft.update!(settings: draft.settings.deep_merge("site" => { "deleted_pages" => [ "gift" ] }))
    expect(described_class.call(apply: true, source_id: plan.source_id, source_digest: plan.source_digest).status).to eq(:skipped)
    expect(described_class.call(apply: true).slugs).to eq([ "gift" ])
    expect(AuditLog.find_by(action: described_class::ACTION)).to be_nil
  end

  it "n’autorise pas un pin sur l’ancien publié tant qu’un brouillon actif existe" do
    before = before_import
    result = described_class.call(apply: true, source_id: live.id, source_digest: live.digest)
    expect(result.status).to eq(:skipped)
    expect(AuditLog.find_by(action: described_class::ACTION)).to be_nil
    expect(before_import).to eq(before)
  end

  it "ne choisit pas entre deux super-admins, avec une sélection manuelle explicite possible" do
    other_super_admin = create(:user, :super_admin)
    later = StudioVersion.create!(author: other_super_admin, name: "Espace d’un autre super-admin", status: "draft",
      settings: { "site" => { "pages" => { "home" => home.deep_merge("title" => "Ne pas reprendre cet accueil") } } })
    expect(described_class.call(apply: true).status).to eq(:skipped)
    expect(AuditLog.find_by(action: described_class::ACTION)).to be_nil

    selection = described_class.call(source_id: draft.id, source_digest: draft.digest)
    expect(selection.status).to eq(:ready)
    result = described_class.call(apply: true, source_id: draft.id, source_digest: draft.digest)
    expect(result.status).to eq(:imported)
    expect(StudioVersion.find(result.draft_id).author).to eq(admin)
    expect(later.reload.site.dig("pages", "home", "title")).to eq("Ne pas reprendre cet accueil")
  end

  it "refuse la fermeture de style et le HTML actif dans un document Studio importé" do
    result = described_class.call(apply: true)
    proposal = StudioVersion.find(result.draft_id)
    login admin
    edited = proposal.settings.deep_dup
    canvas = edited.dig("site", "pages", "gift", "canvas")
    canvas["css"] = %(</style><script id="unexpected-legacy-script">window.test = 1</script>)
    canvas["html"] += %(<script id="unexpected-legacy-script">window.test = 1</script>)
    post builder_preview_admin_site_path(proposal), params: { document: edited.to_json, page: "gift" }
    expect(response).to have_http_status(:ok)
    expect(Nokogiri::HTML5(response.body).at_css("#unexpected-legacy-script")).to be_nil
    expect(response.body).not_to include("window.test = 1")
    expect(StudioVersion.find(proposal.id).digest).to eq(proposal.digest)
  end

  it "ouvre les six pages dans le vrai Studio et conserve les interactions publiques après publication explicite en test" do
    result = described_class.call(apply: true)
    proposal = StudioVersion.find(result.draft_id)
    login admin
    expected_details = { "service-exchanges" => 7, "service-points" => 10, "faq" => 16 }
    described_class::SLUGS.each do |slug|
      get "/#{slug}"
      expect(response).to have_http_status(:not_found)
      get builder_admin_site_path(proposal, page: slug)
      expect(response).to have_http_status(:ok)
      configuration = Nokogiri::HTML5(response.body).at_css("[data-studio-config]")
      markup = Nokogiri::HTML5.fragment(JSON.parse(configuration.text).fetch("initialHtml"))
      expect(markup.css("[data-seos-legacy='#{slug}']")).not_to be_empty
      expect(markup.css("[data-seos-legacy] details summary").size).to eq(expected_details.fetch(slug, 0))
      post builder_preview_admin_site_path(proposal), params: { document: "{}", page: slug }
      expect(response).to have_http_status(:ok)
      preview = Nokogiri::HTML5(response.body)
      expect(preview.css("main h1").size).to eq(1)
      css = preview.css("main style").find { |style| style.text.include?("[data-seos-legacy]") }
      expect(css.text).to include(%([data-seos-legacy-scope="#{slug}"]))
      expect(css.text).not_to include("&quot;")
      expect(preview.css("main img[style*='object-position']")).to be_empty
    end
    expect(StudioVersion.current.id).to eq(live.id)
    # This is an explicit action in the isolated test ORM, never in the code deployed.
    Studio.publish_from_review!(version: proposal, actor: admin, digest: proposal.digest, live_id: live.id)
    described_class::SLUGS.each do |slug|
      get "/#{slug}"
      expect(response).to have_http_status(:ok)
      expect(Nokogiri::HTML5(response.body).css("main details summary").size).to eq(expected_details.fetch(slug, 0))
    end
    get "/gift"
    expect(Nokogiri::HTML5(response.body).at_css("main a[href='/annonces?intent=request']")).to be_present
    expect(live.reload.site.dig("pages", "home", "title")).to eq("Accueil en production")
  end
end
