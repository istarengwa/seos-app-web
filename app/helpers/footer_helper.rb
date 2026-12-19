module FooterHelper
  LEGAL_LABELS = { "cgu" => "Règles et CGU", "confidentialite" => "Confidentialité & RGPD", "cookies" => "Cookies", "mentions-legales" => "Mentions légales" }.freeze
  def unified_legal_url(url)
    return legal_center_path(anchor: "legal-securite") if url == trust_explanation_path
    return legal_center_path(anchor: "legal-introduction") if url == legal_center_path
    return privacy_preferences_path if url == privacy_preferences_path
    slug = url.delete_prefix("/legal/")
    ContentVersion::LEGAL_SLUGS.include?(slug) ? legal_center_path(anchor: "legal-#{slug}") : url
  end
  def footer_groups(chrome)
    items = visible_site_navigation(SiteNavigation.footer(chrome))
    items.slice_when { |a, b| SiteNavigation.group?(a) || SiteNavigation.group?(b) }.map do |section|
      title = SiteNavigation.group?(section.first) ? section.first.fetch("label") : "Liens du site"
      links = SiteNavigation.leaves(section).map do |link|
        [ link.fetch("label"), unified_legal_url(link.fetch("url")) ]
      end
      [ title, links ]
    end
  end
end
