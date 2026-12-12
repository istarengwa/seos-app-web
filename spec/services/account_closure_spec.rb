require "rails_helper"

RSpec.describe Accounts::Closure do
  include ActiveJob::TestHelper
  let(:user) { create(:profile, display_name: "Camille", bio: "Présentation personnelle", phone: "0612345678", address_line: "Adresse privée").user }

  it "désactive immédiatement sans modifier les données et programme exactement 15 jours" do
    listing = create(:listing, user: user)
    login_session, = LoginSession.issue!(user: user, user_agent: "Firefox")
    original = user.profile.attributes
    freeze_time do
      expect { described_class.request!(user: user) }.to have_enqueued_job(AccountErasureJob).at(15.days.from_now)
      closure = user.pending_account_closure
      expect(closure.erase_at).to eq(closure.requested_at + 15.days)
      expect(user.reload).to be_closing
      expect(user).not_to be_active_for_authentication
      expect(login_session.reload.revoked_at).to be_present
      expect(Profile.visible.where(user: user)).not_to exist
      expect(listing.reload).not_to be_publicly_visible
      expect(user.profile.reload.attributes).to eq(original)
      expect(described_class.request!(user: user)).to eq(closure)
      expect(user.account_closures.count).to eq(1)
    end
  end

  it "restaure les données intactes et rend inoffensif un ancien travail de suppression" do
    listing = create(:listing, user: user)
    closure = described_class.request!(user: user)
    travel_to closure.erase_at - 1.second do
      described_class.cancel!(closure: closure)
      expect(user.reload).to be_active
      expect(user.profile.reload).to have_attributes(display_name: "Camille", phone: "0612345678", address_line: "Adresse privée")
      expect(listing.reload).to be_publicly_visible
    end
    next_closure = described_class.request!(user: user)
    travel_to closure.erase_at, with_usec: true do
      AccountErasureJob.perform_now(closure.id)
      expect(user.reload).to be_closing
      expect(next_closure.reload).to be_pending
      expect(user.profile.reload.display_name).to eq("Camille")
    end
  end

  it "refuse toute récupération à l’échéance même avant le passage du travailleur" do
    closure = described_class.request!(user: user)
    travel_to closure.erase_at, with_usec: true do
      expect(closure).not_to be_recoverable
      expect { described_class.cancel!(closure: closure) }.to raise_error(Exchanges::Invalid)
      expect(user.reload).to be_closing
    end
  end

  it "ne contourne pas une suspension de modération et interdit une réactivation directe" do
    closure = described_class.request!(user: user)
    expect { user.update!(status: :active) }.to raise_error(ActiveRecord::RecordInvalid)
    user.reload.update!(status: :suspended)
    described_class.cancel!(closure: closure)
    expect(user.reload).to be_suspended
  end

  it "protège le dernier super administrateur et le propriétaire unique d’une association" do
    admin = create(:user, :super_admin)
    expect { described_class.request!(user: admin) }.to raise_error(Exchanges::Invalid, /super administrateur/)
    create(:user, :super_admin)
    expect { described_class.request!(user: admin) }.to change(AccountClosure, :count).by(1)
    membership = create(:organization_membership, user: user, role: :owner)
    expect { described_class.request!(user: user) }.to raise_error(Exchanges::Invalid, /propriété/)
    create(:organization_membership, organization: membership.organization, role: :owner)
    expect { described_class.request!(user: user) }.to change(AccountClosure, :count).by(1)
  end

  it "efface les données et fichiers tout en conservant les PS transférés et chaque maillon de chaîne" do
    point_rules
    load Rails.root.join("db/community_seeds.rb")
    other = create(:profile).user
    last = create(:profile).user
    exchange = points_exchange(payer: user, provider: other)
    [ user, other ].each { |actor| Exchanges.transition!(request: exchange, actor: actor, action: "confirm", version: exchange.agreement_version) }
    message = exchange.messages.create!(sender: user, body: "Coordonnées secrètes", delivery_key: SecureRandom.uuid)
    incoming = exchange.messages.create!(sender: other, body: "Message de l’autre membre", delivery_key: SecureRandom.uuid)
    chain = Chains.create!(actor: other, name: "Entraide")
    first, = Chains.invite!(chain: chain, actor: other, description: "Aide à Camille")
    Chains.confirm!(service: first, actor: user)
    second, = Chains.invite!(chain: chain, actor: user, description: "Service personnel")
    Chains.confirm!(service: second, actor: last)
    export = Privacy.request!(user: user, kind: "access", details: "Données privées")
    Privacy.export!(request: export, actor: user)
    GoogleIdentity.create!(user: user, uid: "google-private-identifier")
    ContactRequest.create!(email: user.email, subject: "Privé", message: "Contenu privé")
    image = Rails.root.join("app/assets/images/maquette/photo-1581578731548-c64695cc695294a873d9.jpg")
    [ user.profile.avatar, exchange.listing.photos, message.attachment ].each do |attachment|
      attachment.attach(io: File.open(image), filename: "personnel.jpg", content_type: "image/jpeg")
    end
    # The service belongs to the other member: its photos must remain untouched.
    blob_ids = [ user.profile.avatar.blob.id, message.attachment.blob.id, export.export_file.blob.id ]
    ledger = PointEntry.order(:id).pluck(:id, :point_account_id, :amount, :balance_after, :point_operation_id)
    balances = PointAccount.order(:id).pluck(:id, :balance)
    rewards = ChainReward.order(:id).pluck(:id, :chain_service_id, :recipient_id, :points)
    email = user.email
    closure = described_class.request!(user: user)
    AccountErasureJob.perform_now(closure.id)
    expect(user.reload).to be_closing
    expect(message.reload.body).to eq("Coordonnées secrètes")
    travel_to closure.erase_at, with_usec: true do
      2.times { AccountErasureJob.perform_now(closure.id) }
      expect(closure.reload.completed_at).to be_present
      expect(user.reload).to have_attributes(status: "anonymized", encrypted_password: "", unconfirmed_email: nil, confirmed_at: nil, email_notifications: false)
      expect(user.email).not_to eq(email)
      expect(user.profile.reload).to have_attributes(status: "anonymized", display_name: "Ancien membre", bio: nil, phone: nil, address_line: nil)
      expect(PointEntry.order(:id).pluck(:id, :point_account_id, :amount, :balance_after, :point_operation_id)).to eq(ledger)
      expect(PointAccount.order(:id).pluck(:id, :balance)).to eq(balances)
      expect(ChainReward.order(:id).pluck(:id, :chain_service_id, :recipient_id, :points)).to eq(rewards)
      expect(first.reload).to have_attributes(status: "confirmed", provider_id: other.id, beneficiary_id: user.id, position: 1)
      expect(second.reload).to have_attributes(status: "confirmed", provider_id: user.id, beneficiary_id: last.id, position: 2)
      expect(first.description).to eq(Accounts::Erasure::REMOVED)
      expect(chain.reload.next_provider).to eq(last)
      expect(message.reload).to have_attributes(body: Accounts::Erasure::REMOVED)
      expect(message.removed_at).to be_present
      expect(incoming.reload.body).to eq("Message de l’autre membre")
      expect(exchange.reload).to be_completed
      expect(exchange.agreement.keys).not_to include("location", "consideration", "scheduled_at")
      expect(exchange.request_events.pluck(:details).compact).to be_empty
      expect(ActiveStorage::Blob.where(id: blob_ids)).not_to exist
      expect(exchange.listing.photos).to be_attached
      expect(export.reload).not_to be_export_available
      expect(ContactRequest.count).to eq(0)
      expect(GoogleIdentity.where(user: user)).not_to exist
      expect(LoginSession.where(user: user)).not_to exist
      expect(Notification.where(user: user)).not_to exist
      expect { described_class.cancel!(closure: closure) }.to raise_error(Exchanges::Invalid)
      expect { second.update!(description: "Changement interdit") }.to raise_error(ActiveRecord::ReadOnlyRecord)
      expect { PointOperation.committed.first.update!(reason: "Changement interdit") }.to raise_error(ActiveRecord::RecordInvalid)
      following, = Chains.invite!(chain: chain, actor: last, description: "La chaîne continue")
      Chains.confirm!(service: following, actor: create(:profile).user)
      expect(chain.chain_services.where(status: "confirmed").order(:position).pluck(:id).first(2)).to eq([ first.id, second.id ])
    end
  end

  it "reprend une suppression échouée sans la déclarer terminée" do
    closure = described_class.request!(user: user)
    travel_to closure.erase_at, with_usec: true do
      allow_any_instance_of(Accounts::Erasure).to receive(:call).and_raise(IOError, "Stockage indisponible")
      expect { described_class.erase!(closure: closure) }.to raise_error(IOError)
      expect(closure.reload).to be_pending
      expect(user.reload).to be_closing
      expect { AccountClosureMaintenanceJob.perform_now }.to have_enqueued_job(AccountErasureJob).with(closure.id)
    end
  end

  it "efface aussi les preuves de quêtes, candidatures, invitations et anciens liens personnels" do
    point_rules
    load Rails.root.join("db/community_seeds.rb")
    owner = create(:profile).user
    listing = create(:listing, user: user, description: "Description personnelle", availability: "Disponibilités personnelles")
    audit = AuditLog.create!(actor: owner, target: listing, action: "listing.review", reason: "Précisions personnelles sur Camille")
    mission = VolunteerMission.create!(organization: create(:organization), title: "Mission")
    application = MissionApplication.create!(volunteer_mission: mission, user: user, message: "Ma candidature privée", starts_on: Date.current, ends_on: Date.tomorrow)
    mission_message = application.mission_messages.create!(user: user, body: "Mon message privé", delivery_key: SecureRandom.uuid)
    quest = Achievement.create!(slug: "preuve-privee", name: "Preuve", description: "Mon action", event_name: "manual", reward_key: "written")
    proof = Achievements.submit!(user: user, achievement: quest, evidence: "Preuve personnelle")
    proof.proof.attach(io: StringIO.new("image"), filename: "preuve.jpg", content_type: "image/jpeg")
    blob_id = proof.proof.blob.id
    testimonial = Testimonial.create!(user: user, kind: "written", quote: "Mon témoignage", display_name_snapshot: "Camille", public_location_snapshot: "Lyon", consent_version: Testimonial::CONSENT_VERSION, consented_at: Time.current)
    invitation = OrganizationInvitation.create!(organization: mission.organization, invited_by: owner, email: user.email, role: "editor", token_digest: SecureRandom.hex(32), expires_at: 1.day.from_now)
    login_block = LoginBlock.create!(actor: owner, email_digest: LoginBlock.digest(user.email), reason: "Blocage ancien", expires_at: 1.day.from_now)
    original_slug = user.profile.public_slug
    original_listing_slug = listing.slug
    closure = described_class.request!(user: user)
    travel_to closure.erase_at, with_usec: true do
      described_class.erase!(closure: closure)
      expect(application.reload).to have_attributes(message: Accounts::Erasure::REMOVED, status: "withdrawn")
      expect(mission_message.reload.body).to eq(Accounts::Erasure::REMOVED)
      expect(proof.reload.evidence).to eq(Accounts::Erasure::REMOVED)
      expect(ActiveStorage::Blob.where(id: blob_id)).not_to exist
      expect(testimonial.reload).to have_attributes(status: "removed", display_name_snapshot: "Ancien membre", public_location_snapshot: nil)
      expect(invitation.reload.email).to eq("deleted@deleted.invalid")
      expect(invitation.revoked_at).to be_present
      expect(LoginBlock.where(id: login_block.id)).not_to exist
      expect(listing.reload).to have_attributes(status: "removed", description: nil, availability: nil, city: nil)
      expect(listing.slug).not_to eq(original_listing_slug)
      expect(user.profile.reload.public_slug).not_to eq(original_slug)
      expect(audit.reload.reason).to eq("Compte anonymisé")
      expect(mission.reload.title).to eq("Mission")
    end
  end
end
