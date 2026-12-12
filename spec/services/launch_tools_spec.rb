require "rails_helper"
RSpec.describe "Outils de lancement", type: :service do
  let(:actor) { create(:user, :super_admin) }
  let(:second) { create(:user, :super_admin) }
  let(:user) { create(:user) }
  it "valide, publie et restaure le défaut sans modifier l’historique" do
    version = Studio.change!(actor: actor, name: "Variante", settings: { "tokens" => { "radius" => "18px" }, "pages" => { "home" => { "title" => "Bonjour" } } })
    expect { Studio.transition!(version: version, actor: actor, action: "publish", reason: "Test") }.to raise_error(Exchanges::Invalid)
    Studio.transition!(version: version, actor: actor, action: "validate", reason: "Contrôles")
    Studio.transition!(version: version, actor: actor, action: "publish", reason: "Validé")
    expect(StudioVersion.current).to eq(version)
    expect { version.update!(name: "Modifié") }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect { version.destroy! }.to raise_error(ActiveRecord::ReadOnlyRecord)
    reset = Studio.change!(actor: actor, name: "Défaut", settings: {}, source: version, reset: "site")
    expect(reset.settings).to eq({})
    expect(version.reload.page("home")["title"]).to eq("Bonjour")
  end
  it "refuse le code libre et les contrastes insuffisants" do
    expect { Studio.change!(actor: actor, name: "CSS", settings: { "tokens" => { "radius" => "url(https://example.test)" } }) }.to raise_error(ActiveRecord::RecordInvalid)
    version = Studio.change!(actor: actor, name: "Illisible", settings: { "tokens" => { "ink" => "#FFFFFF" } })
    expect { Studio.transition!(version: version, actor: actor, action: "validate", reason: "Test") }.to raise_error(Exchanges::Invalid)
    expect { Studio.change!(actor: user, name: "Interdit", settings: {}) }.to raise_error(Pundit::NotAuthorizedError)
  end
  it "fige une sélection, interdit l’auto-approbation et révoque les sessions" do
    login, = LoginSession.issue!(user: user, user_agent: "Firefox")
    operation = Operations.preview!(actor: actor, ids: [ user.id ], reason: "Abus vérifié")
    expect { Operations.execute!(operation: operation, actor: actor) }.to raise_error(Pundit::NotAuthorizedError)
    Operations.execute!(operation: operation, actor: second)
    expect(user.reload).to be_suspended
    expect(login.reload.revoked_at).to be_present
    expect { Operations.execute!(operation: operation, actor: second) }.not_to change(AuditLog, :count)
    expect { Operations.preview!(actor: actor, ids: [ second.id ], reason: "Interdit") }.to raise_error(Exchanges::Invalid)
  end
  it "expire la blacklist et ne conserve pas l’adresse en clair" do
    LoginBlock.create!(actor: actor, email_digest: LoginBlock.digest(user.email), reason: "Abus", expires_at: 1.hour.from_now)
    expect(user).not_to be_active_for_authentication
    expect(LoginBlock.last.email_digest).not_to include(user.email)
    travel 2.hours do
      expect(user).to be_active_for_authentication
    end
  end
  it "lie Google seulement depuis un compte authentifié et refuse les membres suspendus" do
    auth = { "provider" => "google_oauth2", "uid" => "google-sub-123", "info" => { "email_verified" => true, "email" => user.email } }
    expect { GoogleIdentity.resolve!(auth: auth) }.to raise_error(Exchanges::Invalid)
    expect(GoogleIdentity.resolve!(auth: auth, user: user)).to eq(user)
    expect(GoogleIdentity.resolve!(auth: auth)).to eq(user)
    expect { GoogleIdentity.resolve!(auth: auth, user: actor) }.to raise_error(Exchanges::Invalid)
    user.update!(status: "suspended")
    expect { GoogleIdentity.resolve!(auth: auth) }.to raise_error(Pundit::NotAuthorizedError)
    expect { GoogleIdentity.resolve!(auth: auth.merge("provider" => "fake")) }.to raise_error(Exchanges::Invalid)
  end
end

RSpec.describe "Reset éditorial", type: :service do
  it "restaure plusieurs pages dans de nouvelles versions sans toucher leur historique" do
    actor = create(:user, :super_admin)
    originals = %w[don echange].map { |slug| create(:content_version, author: actor, kind: "page", slug: slug, title: "Titre d’origine #{slug}", published_at: 2.days.ago) }
    originals.each { |original| create(:content_version, author: actor, kind: "page", slug: original.slug, version: 2, title: "Titre modifié", published_at: 1.day.ago) }
    reset = Studio.change!(actor: actor, settings: {}, name: "Restaurer le site", reset: "site")
    expect(reset.settings["editorial_resets"]).to match_array(originals.map(&:id))
    expect(ContentVersion.current("page", "don").title).to eq("Titre modifié")
    %w[validate publish].each { |action| Studio.transition!(version: reset, actor: actor, action: action, reason: "Retour validé") }
    originals.each do |original|
      current = ContentVersion.current("page", original.slug)
      expect(current.title).to eq(original.title)
      expect(current.version).to eq(3)
      expect(original.reload.title).to include("origine")
    end
    expect { Studio.transition!(version: reset, actor: actor, action: "publish", reason: "Rejouer") }.to raise_error(Exchanges::Invalid)
  end
end
