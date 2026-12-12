require "rails_helper"

RSpec.describe "Consultation des conversations pour modération", type: :request do
  let(:admin) { create(:user, :super_admin) }
  let(:conversation) { create(:service_request) }
  let!(:message) { conversation.messages.create!(sender: conversation.requester, body: "MESSAGE PRIVÉ — suspicion d’arnaque", delivery_key: SecureRandom.uuid) }

  before { login admin }

  def reveal(record = conversation)
    post reveal_admin_conversation_path(record, kind: "services"), params: { reason: "Vérification d’une suspicion d’arnaque" }
    expect(response).to have_http_status(:ok)
    Nokogiri::HTML5(response.body).at_css('input[name="access"]')["value"]
  end

  it "masque le contenu avant justification puis audite la lecture sans marquer les messages comme lus" do
    get admin_conversations_path(kind: "services", q: conversation.requester.profile.display_name)
    expect(response.body).to include(conversation.listing.title)
    expect(response.body).not_to include("MESSAGE PRIVÉ")
    get admin_conversation_path(conversation, kind: "services")
    expect(response.body).not_to include("MESSAGE PRIVÉ")
    expect { post reveal_admin_conversation_path(conversation, kind: "services"), params: { reason: "" } }.not_to change(AuditLog, :count)
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).not_to include("MESSAGE PRIVÉ")
    access = reveal
    expect(response.body).to include("MESSAGE PRIVÉ")
    expect(message.reload.read_at).to be_nil
    expect(AuditLog.last).to have_attributes(actor: admin, target: conversation, action: "conversation.consulted")
    expect(AuditLog.last.attributes.to_json).not_to include("MESSAGE PRIVÉ")
    get admin_conversation_path(conversation, kind: "services", access: access)
    expect(response).to have_http_status(:ok)
    expect(response.headers["Cache-Control"]).to include("no-store")
    expect(response.headers["Referrer-Policy"]).to eq("no-referrer")
    expect(AuditLog.last.action).to eq("conversation.read")
  end

  it "lie l’accès à la conversation, au super-admin et à une durée limitée" do
    access = reveal
    other = create(:service_request)
    get admin_conversation_path(other, kind: "services", access: access)
    expect(response).to have_http_status(:forbidden)
    get admin_conversation_path(conversation, kind: "services", access: "#{access}x")
    expect(response).to have_http_status(:forbidden)
    travel 16.minutes do
      get admin_conversation_path(conversation, kind: "services", access: access)
      expect(response).to have_http_status(:forbidden)
    end
    delete destroy_user_session_path
    login create(:user, :super_admin)
    get admin_conversation_path(conversation, kind: "services", access: access)
    expect(response).to have_http_status(:forbidden)
    expect(response.body).not_to include("MESSAGE PRIVÉ")
  end

  it "refuse aux administrateurs ordinaires la lecture même avec les permissions de support" do
    delete destroy_user_session_path
    manager = create(:user, :admin)
    %w[exchanges.support reports.manage].each { |permission| grant(manager, permission) }
    login manager
    get admin_conversations_path(kind: "services")
    expect(response).to have_http_status(:forbidden)
    post reveal_admin_conversation_path(conversation, kind: "services"), params: { reason: "Tentative" }
    expect(response).to have_http_status(:forbidden)
    get admin_conversation_path(conversation, kind: "services")
    expect(response).to have_http_status(:forbidden)
  end

  it "protège les pièces jointes par le même accès et garde fermée la route des participants" do
    SafeImage.attach!(message.attachment, Rack::Test::UploadedFile.new(Rails.root.join("app/assets/images/seos-logo.png"), "image/png"))
    get media_path(message.attachment.attachment)
    expect(response).to have_http_status(:not_found)
    path = attachment_admin_conversation_path(conversation, kind: "services", message_id: message.id)
    get path
    expect(response).to have_http_status(:forbidden)
    access = reveal
    get path, params: { access: access }
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("image/jpeg")
    expect(AuditLog.last.action).to eq("conversation.attachment_view")
    other = create(:service_request)
    get attachment_admin_conversation_path(other, kind: "services", message_id: message.id, access: access)
    expect(response).to have_http_status(:forbidden)
  end

  it "masque puis restaure un message avec motif sans le réécrire, ni répondre à la place du membre" do
    access = reveal
    values = { access: access, message_id: message.id, decision: "hide", expected_removed: "false", reason: "" }
    post moderate_admin_conversation_path(conversation, kind: "services"), params: values
    expect(response).to have_http_status(:unprocessable_content)
    expect(message.reload.removed_at).to be_nil
    post moderate_admin_conversation_path(conversation, kind: "services"), params: values.merge(reason: "Tentative d’escroquerie")
    expect(response).to have_http_status(:ok)
    expect(message.reload.removed_at).to be_present
    expect(message.body).to include("MESSAGE PRIVÉ")
    expect(AuditLog.last.action).to eq("message.hide")
    post moderate_admin_conversation_path(conversation, kind: "services"), params: values.merge(decision: "restore", expected_removed: "true", reason: "Réexamen effectué")
    expect(message.reload.removed_at).to be_nil
    post account_service_request_messages_path(conversation), params: { message: { body: "Impersonation", delivery_key: SecureRandom.uuid } }
    expect(response).to have_http_status(:not_found)
    expect(conversation.messages.count).to eq(1)
  end

  it "permet aussi d’examiner les échanges d’une candidature associative sans révéler l’adresse de la mission" do
    mission = world_mission
    application = MissionApplication.create!(volunteer_mission: mission, user: create(:profile).user, message: "CANDIDATURE PRIVÉE", starts_on: mission.starts_on, ends_on: mission.ends_on)
    application.mission_messages.create!(user: application.user, body: "MESSAGE MISSION PRIVÉ", delivery_key: SecureRandom.uuid)
    get admin_conversations_path(kind: "missions")
    expect(response.body).to include(mission.title)
    expect(response.body).not_to include("CANDIDATURE PRIVÉE", "MESSAGE MISSION PRIVÉ")
    post reveal_admin_conversation_path(application, kind: "missions"), params: { reason: "Vérification d’une candidature" }
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("CANDIDATURE PRIVÉE", "MESSAGE MISSION PRIVÉ")
    expect(response.body).not_to include(mission.private_address)
    expect(AuditLog.last).to have_attributes(target: application, action: "conversation.consulted")
  end
end
