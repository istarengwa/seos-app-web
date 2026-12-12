require "rails_helper"

RSpec.describe "Administration des règles de Points Services", type: :request do
  let(:admin) { create(:user, :super_admin) }
  before { point_rules; login admin }

  def simulate(configuration = PointRuleVersion::DEFAULT_ENGAGEMENT.merge("welcome" => 40, "referral" => 20))
    post admin_point_rules_path, params: { operation: "simulate", family: "engagement", name: "Barème de lancement", configuration: configuration, reason: "Ajustement des récompenses" }
  end

  it "prépare, simule puis publie immédiatement sans réécrire les opérations historiques" do
    member = create(:profile).user
    original = Points::Rewards.welcome!(member)
    previous = PointRuleVersion.current("engagement")
    get admin_point_rules_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Règles des Points Services", "Parrainage qualifié")
    simulate
    expect(response).to have_http_status(:see_other)
    draft = PointRuleVersion.last
    expect(draft.status).to eq("simulated")
    expect(PointRuleVersion.current("engagement")).to eq(previous)
    get admin_point_rules_path
    expect(response.body).to include("Confirmer et publier ces règles")
    post admin_point_rules_path, params: { operation: "publish", record_id: draft.id, reason: "Simulation vérifiée" }
    expect(response).to have_http_status(:see_other)
    expect(PointRuleVersion.current("engagement")).to eq(draft)
    expect(original.reload.point_entries.where(amount: 1..).sum(:amount)).to eq(30)
    newcomer = create(:profile).user
    expect(Points::Rewards.welcome!(newcomer).point_entries.where(amount: 1..).sum(:amount)).to eq(40)
    expect(previous.reload.configuration["referral"]).to eq(15)
  end

  it "refuse les changements incohérents, les publications sans simulation et les simulations obsolètes" do
    simulate(PointRuleVersion::DEFAULT_ENGAGEMENT.merge("silver_after" => 50, "gold_after" => 10))
    expect(response).to have_http_status(:unprocessable_content)
    simulate
    first = PointRuleVersion.last
    simulate
    second = PointRuleVersion.last
    post admin_point_rules_path, params: { operation: "publish", record_id: first.id, reason: "Validé" }
    post admin_point_rules_path, params: { operation: "publish", record_id: second.id, reason: "Ancienne simulation" }
    expect(response).to have_http_status(:unprocessable_content)
    expect(second.reload.status).to eq("simulated")
    expect(response.body).to include("actives ont changé")
  end

  it "programme un nouveau repère par tranches de 10 PS et refuse les tranches fractionnaires" do
    post admin_point_rules_path, params: { operation: "simulate", family: "valuation", name: "Repère V2", euros_per_step: 25, points_per_step: 20, maximum_euros: 2500, effective_at: 1.day.from_now.iso8601, reason: "Repère adapté" }
    expect(response).to have_http_status(:see_other)
    draft = PointRuleVersion.last
    expect(draft.estimate(2501)["points_from"]).to eq(40)
    post admin_point_rules_path, params: { operation: "publish", record_id: draft.id, reason: "Validé" }
    expect(PointRuleVersion.current("valuation")).not_to eq(draft)
    travel 25.hours do
      expect(PointRuleVersion.current("valuation")).to eq(draft)
    end
    expect do
      post admin_point_rules_path, params: { operation: "simulate", family: "valuation", name: "Invalide", euros_per_step: 20, points_per_step: 15, maximum_euros: 2000, reason: "Test" }
    end.not_to change(PointRuleVersion, :count)
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "réserve l’interface et les actions au super administrateur" do
    delete destroy_user_session_path
    manager = create(:user, :admin)
    grant(manager, "points.rules")
    login manager
    get admin_point_rules_path
    expect(response).to have_http_status(:forbidden)
    simulate
    expect(response).to have_http_status(:forbidden)
  end
end
