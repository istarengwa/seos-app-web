require "rails_helper"

RSpec.describe "Budgets des services en Points Services" do
  let(:member) { create(:profile).user }
  before { point_rules }

  def spend(user, amount)
    Points::Ledger.post!(debit: PointAccount.for!(user), credit: PointAccount.system!, amount: amount, key: SecureRandom.uuid, kind: "admin_adjustment", source: user, reason: "Autre dépense")
  end

  it "refuse une demande d’aide au-delà du solde et un prix hors du pas de 10" do
    listing = build(:listing, user: member, intent: "request", exchange_mode: "points", estimated_points: 30)
    expect(listing).not_to be_valid
    expect(listing.errors[:estimated_points].join).to include("solde")
    fund_points(member, 30)
    expect(listing).to be_valid
    [ 0, 1, 15, 25, 999_999 ].each do |amount|
      listing.estimated_points = amount
      expect(listing).not_to be_valid
    end
    listing.assign_attributes(intent: "offer", estimated_points: 100)
    expect(listing).to be_valid
  end

  it "retire immédiatement du catalogue une demande devenue non financée sans supprimer l’annonce" do
    fund_points(member, 40)
    listing = create(:listing, user: member, intent: "request", exchange_mode: "points", estimated_points: 30)
    expect(Catalogue.call({})).to include(listing)
    spend(member, 20)
    expect(listing.reload.points_available?).to be(false)
    expect(Catalogue.call({})).not_to include(listing)
    expect(listing.status).to eq("published")
    expect { Exchanges.create!(listing: listing, actor: create(:profile).user) }.to raise_error(Exchanges::Invalid, /disponible/)
    fund_points(member, 10)
    expect(listing.reload.publicly_visible?).to be(true)
  end

  it "refuse une prise de contact ou une négociation au-delà du solde et contrôle à nouveau les confirmations" do
    offer = create(:listing, exchange_mode: "points", estimated_points: 20)
    expect { Exchanges.create!(listing: offer, actor: member) }.to raise_error(Exchanges::Invalid, /insuffisant/)
    fund_points(member, 30)
    request = Exchanges.create!(listing: offer, actor: member)
    Exchanges.transition!(request: request, actor: offer.user, action: "accept")
    terms = { scheduled_at: 1.day.from_now.iso8601, location: "Appel", mode: "remote", points: 40 }
    expect { Exchanges.transition!(request: request, actor: member, action: "propose", terms: terms) }.to raise_error(Exchanges::Invalid, /insuffisant/)
    expect { Exchanges.transition!(request: request, actor: member, action: "propose", terms: terms.merge(points: 25)) }.to raise_error(Exchanges::Invalid, /multiple de 10/)
    expect { Exchanges.transition!(request: request, actor: member, action: "propose", terms: terms.merge(points: 10.5)) }.to raise_error(Exchanges::Invalid, /multiple de 10/)
    Exchanges.transition!(request: request, actor: member, action: "propose", terms: terms.merge(points: 30))
    spend(member, 10)
    expect { Exchanges.transition!(request: request, actor: offer.user, action: "agree", version: request.agreement_version) }.to raise_error(Exchanges::Invalid, /insuffisant/)
    fund_points(member, 10)
    Exchanges.transition!(request: request, actor: offer.user, action: "agree", version: request.agreement_version)
    spend(member, 10)
    expect { Exchanges.transition!(request: request, actor: member, action: "confirm", version: request.agreement_version) }.to raise_error(Exchanges::Invalid, /insuffisant/)
    expect(request.reload.requester_confirmed_at).to be_nil
  end

  it "empêche deux transferts de dépenser le même solde" do
    fund_points(member, 30)
    first = points_exchange(payer: member)
    second = points_exchange(payer: member)
    [ first, second ].each { |record| Exchanges.transition!(request: record, actor: record.provider, action: "confirm", version: record.agreement_version) }
    Exchanges.transition!(request: first, actor: member, action: "confirm", version: first.agreement_version)
    expect { Exchanges.transition!(request: second, actor: member, action: "confirm", version: second.agreement_version) }.to raise_error(Exchanges::Invalid, /insuffisant/)
    expect(PointAccount.for!(member).balance).to eq(10)
    expect(second.reload.requester_confirmed_at).to be_nil
  end

  it "conserve un accord antérieur dont le montant n’était pas un multiple de dix" do
    fund_points(member, 30)
    request = points_exchange(payer: member)
    request.update!(agreement: request.agreement.except("points_step").merge("points" => 25))
    [ member, request.provider ].each { |actor| Exchanges.transition!(request: request, actor: actor, action: "confirm", version: request.agreement_version) }
    expect(request.reload).to be_completed
    expect(PointAccount.for!(member).balance).to eq(5)
  end

  it "interdit aussi un solde négatif si une écriture passe directement par les modèles" do
    account = PointAccount.for!(member)
    operation = PointOperation.create!(kind: "admin_adjustment", source: member, reason: "Test de garde", idempotency_key: SecureRandom.uuid)
    expect { operation.point_entries.create!(point_account: account, amount: -10, balance_after: -10) }.to raise_error(ActiveRecord::RecordInvalid)
    expect(account.reload.balance).to eq(0)
    expect(operation.point_entries).to be_empty
  end
end
