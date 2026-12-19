require "rails_helper"

RSpec.describe "Navigation versionnée du site", type: :request do
  it "refuse les groupes imbriqués, les liens actifs et un pied de page géré sans liens légaux" do
    expect(SiteDesign.valid?("header" => { "links" => [ SiteNavigation.group("Menu", [ SiteNavigation.link("FAQ", "/faq") ]) ] })).to be(true)
    expect(SiteDesign.valid?("header" => { "links" => [ SiteNavigation.group("Menu", [ SiteNavigation.group("Autre", [ SiteNavigation.link("FAQ", "/faq") ]) ]) ] })).to be(false)
    expect(SiteDesign.valid?("header" => { "links" => [ SiteNavigation.group("Menu", [ SiteNavigation.link("Piège", "//example.test") ]) ] })).to be(false)
    expect(SiteDesign.valid?("footer" => { "managed_links" => true, "links" => [ SiteNavigation.link("FAQ", "/faq") ] })).to be(false)
  end

  it "filtre un sous-lien protégé et les pages retirées dans les deux menus et garde les autres liens" do
    admin = create(:user, :super_admin)
    allow(AppFeatures).to receive(:enabled?).and_call_original
    allow(AppFeatures).to receive(:enabled?).with("voyage").and_return(false)
    menu = SiteNavigation.group("Menu mixte", [
      SiteNavigation.link("Voyager caché", "/voyage-solidaire"),
      SiteNavigation.link("Page retirée", "/faq"),
      SiteNavigation.link("Compte conservé", "/compte")
    ])
    StudioVersion.create!(author: admin, name: "Navigation publiée de recette", published_at: Time.current, status: "published",
      settings: { "site" => { "deleted_pages" => [ "faq" ], "header" => { "links" => [ menu ] },
        "footer" => { "links" => [ menu ] } } })
    get root_path
    expect(response).to have_http_status(:ok)
    doc = Nokogiri::HTML5(response.body)
    expect(doc.css("header .site-nav-submenu a").map { |link| link["href"] }).to eq(%w[/compte /compte])
    expect(doc.css("footer a[href='/voyage-solidaire'], footer a[href='/faq']")).to be_empty
    expect(doc.css("footer a[href='/compte']")).not_to be_empty
  end
end
