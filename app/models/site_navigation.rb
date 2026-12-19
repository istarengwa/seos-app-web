# A link, or a single group of links. No HTML and no recursively nested menus.
class SiteNavigation
  LIMIT = 24
  GROUP_LIMIT = 12
  LEGACY_GROUPS = {
    "Échanger" => [ [ "Dons", "gift" ], [ "Échanges de services", "service-exchanges" ],
      [ "Points Services", "service-points" ], [ "Échanges professionnels", "professional-exchanges" ] ],
    "À propos" => [ [ "L’association", "about-us" ], [ "FAQ", "faq" ] ]
  }.freeze

  def self.link(label, url) = { "label" => label, "url" => url }
  def self.group(label, children) = { "label" => label, "children" => children }
  def self.group?(entry) = entry.key?("children")

  def self.valid?(items)
    items.is_a?(Array) && items.size <= LIMIT && items.all? do |item|
      if item.is_a?(Hash) && item.keys.sort == %w[children label]
        label?(item["label"]) && item["children"].is_a?(Array) &&
          item["children"].size.between?(1, GROUP_LIMIT) && item["children"].all? { |child| valid_link?(child) }
      else
        valid_link?(item)
      end
    end
  end

  def self.label?(value) = SiteDesign.text?(value) && value.present?

  def self.valid_link?(item)
    item.is_a?(Hash) && item.keys.sort == %w[label url] && label?(item["label"]) && SiteDesign.safe_url?(item["url"])
  end

  def self.leaves(items)
    items.flat_map { |item| group?(item) ? item.fetch("children") : [ item ] }
  end

  def self.visible(items, &allowed)
    items.filter_map do |item|
      if group?(item)
        children = item.fetch("children").select(&allowed)
        item.merge("children" => children) if children.any?
      elsif allowed.call(item)
        item
      end
    end
  end

  def self.required_footer_paths
    r = Rails.application.routes.url_helpers
    [ r.legal_path("cgu"), r.legal_center_path, r.legal_path("mentions-legales"),
      r.legal_path("confidentialite"), r.legal_path("cookies"), r.privacy_preferences_path ]
  end

  def self.footer(chrome)
    return chrome.fetch("links").deep_dup if chrome["managed_links"]

    r = Rails.application.routes.url_helpers
    existing = {
      "Découvrir" => [ [ "Le concept", "/#presentation" ], [ "Les annonces", "/annonces" ], [ "Associations", r.associations_path ],
        [ "Partenaires", r.partnership_page_path ], [ "Chaîne d’entraide", "/#chaines" ] ],
      "Participer" => [ [ "Publier", r.new_account_listing_path ], [ "Voyage solidaire", r.volunteer_missions_path ],
        [ "Mon espace", r.account_root_path ], [ "Contact", r.contact_path ] ],
      "Confiance" => [ [ "Sécurité", r.trust_explanation_path ], [ "Règles et CGU", r.legal_path("cgu") ], [ "Centre légal", r.legal_center_path ] ],
      "Informations légales" => [ [ "Mentions légales", r.legal_path("mentions-legales") ], [ "Confidentialité & RGPD", r.legal_path("confidentialite") ],
        [ "Cookies", r.legal_path("cookies") ], [ "Gérer mes cookies", r.privacy_preferences_path ] ]
    }
    leaves(chrome.fetch("links")).each do |item|
      url = item.fetch("url")
      url = "/#presentation" if url == "/decouvrir/fonctionnement"
      original = existing.values.flatten(1).find { |entry| entry.last == url }
      if original
        original[0] = item.fetch("label")
      else
        existing["Découvrir"] << [ item.fetch("label"), url ]
      end
    end
    existing.flat_map do |label, pairs|
      # Preserve existing flat lists at the edge of the old limit: split any long column.
      pairs.each_slice(GROUP_LIMIT).map { |slice| group(label, slice.map { |title, url| link(title, url) }) }
    end
  end

  def self.add_legacy_pages(settings)
    copy = settings.deep_dup
    site = copy["site"] ||= {}
    header = SiteDesign.chrome("header", site.fetch("header", {})).fetch("links")
    footer = footer(SiteDesign.chrome("footer", site.fetch("footer", {})))
    initial_header, initial_footer = header.deep_dup, footer.deep_dup

    LEGACY_GROUPS.each do |label, pages|
      append_group!(header, label, missing_legacy_links(header, pages))
      # Keep the existing footer columns, adding these links to their natural sections.
      footer_label = label == "Échanger" ? "Participer" : "Découvrir"
      append_group!(footer, footer_label, missing_legacy_links(footer, pages))
    end

    if header != initial_header
      (site["header"] ||= {})["links"] = header
    end
    if footer != initial_footer
      chrome = site["footer"] ||= {}
      chrome["links"] = footer
      chrome["managed_links"] = true
    end
    copy
  end

  def self.missing_legacy_links(items, pages)
    paths = leaves(items).map { |item| item.fetch("url").split(/[?#]/, 2).first.delete_suffix("/") }
    pages.filter_map do |label, slug|
      link(label, "/#{slug}") if (SiteDesign.page_paths(slug) & paths).empty?
    end
  end
  private_class_method :missing_legacy_links

  def self.append_group!(items, label, additions)
    return if additions.empty?

    existing = items.find { |item| group?(item) && item["label"] == label }
    if existing
      available = GROUP_LIMIT - existing.fetch("children").size
      existing.fetch("children").concat(additions.shift(available))
    end
    items << group(label, additions) if additions.any?
  end
  private_class_method :append_group!
end
