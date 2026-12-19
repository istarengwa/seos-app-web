# A declarative document: user content never supplies HTML, CSS or JavaScript.
class SiteDesign
  SOURCE = Rails.root.join("config/studio/maquette.json")
  LEGACY_SEOS_PAGES = %w[gift service-exchanges service-points about-us faq professional-exchanges].freeze
  RETIRED_TEMPLATES = %w[home-10 community-support].freeze
  ATOMIC_TEMPLATES = %w[heading paragraph image button divider spacer text].freeze
  CHROME = {
    "header" => { "mobile_join_label" => "Créer un compte", "join_label" => "Rejoindre SEOS", "login_label" => "Connexion", "account_label" => "Mon espace", "logo" => "seos-logo.png", "alt" => "SEOS", "links" => [ { "label" => "Découvrir", "url" => "/" }, { "label" => "Annonces", "url" => "/annonces" }, { "label" => "La communauté", "url" => "/communaute" }, { "label" => "Voyage solidaire", "url" => "/voyage-solidaire" } ] },
    "footer" => { "managed_links" => false, "logo" => "seos-logo.png", "alt" => "SEOS", "title" => "La communauté francophone d’entraide et d’échange de services.", "description" => "", "links" => [
      { "label" => "Le concept", "url" => "/#presentation" }, { "label" => "Les annonces", "url" => "/annonces" }, { "label" => "Chaîne d’entraide", "url" => "/#site-section-home-4" },
      { "label" => "Publier", "url" => "/compte/annonces/new" }, { "label" => "Voyage solidaire", "url" => "/voyage-solidaire" }, { "label" => "Mon espace", "url" => "/compte" }, { "label" => "Contact", "url" => "/contact" },
      { "label" => "Sécurité", "url" => "/confiance" }, { "label" => "Règles et CGU", "url" => "/legal/cgu" }, { "label" => "Centre légal", "url" => "/legal" },
      { "label" => "Mentions légales", "url" => "/legal/mentions-legales" }, { "label" => "Confidentialité & RGPD", "url" => "/legal/confidentialite" }, { "label" => "Cookies", "url" => "/legal/cookies" }, { "label" => "Gérer mes cookies", "url" => "/preferences-confidentialite" }
    ] }
  }.freeze
  def self.reference = @reference ||= JSON.parse(SOURCE.read)
  def self.templates
    reference.fetch("sections").merge(JSON.parse(Rails.root.join("config/studio/legal.json").read)).merge(JSON.parse(Rails.root.join("config/studio/travel.json").read)).merge("spacer" => { "name" => "Section vide", "html" => "", "fields" => {
      "height" => { "type" => "height", "label" => "Hauteur sur ordinateur (px)", "default" => "96" },
      "mobile_height" => { "type" => "height", "label" => "Hauteur sur téléphone (px)", "default" => "48" }
    } }).merge(JSON.parse(Rails.root.join("config/studio/community.json").read)).merge("text" => { "name" => "Texte et bouton", "fields" => {
      "title" => { "type" => "text", "label" => "Titre", "default" => "Votre titre" },
      "body" => { "type" => "text", "label" => "Contenu", "default" => "Votre contenu" },
      "label" => { "type" => "text", "label" => "Bouton", "default" => "En savoir plus" },
      "url" => { "type" => "url", "label" => "Destination", "default" => "/contact" }
    } }).merge(
      "heading" => { "name" => "Titre", "html" => '<section class="section builder-atomic builder-heading"><div class="container"><h2><span data-field="text">Votre titre</span></h2></div></section>', "fields" => {
        "text" => { "type" => "text", "label" => "Titre", "default" => "Votre titre" }
      } },
      "paragraph" => { "name" => "Texte", "html" => '<section class="section builder-atomic builder-paragraph"><div class="container"><div data-field="text">Écrivez votre texte ici.</div></div></section>', "fields" => {
        "text" => { "type" => "text", "label" => "Texte", "default" => "Écrivez votre texte ici." }
      } },
      "image" => { "name" => "Image", "html" => '<section class="section builder-atomic builder-image"><div class="container"><figure><img data-image="image" data-alt="alt" src="maquette/photo-1581578731548-c64695cc695294a873d9.jpg" alt="Une scène d’entraide"><figcaption data-field="caption">Votre légende</figcaption></figure></div></section>', "fields" => {
        "image" => { "type" => "image", "label" => "Image", "default" => "maquette/photo-1581578731548-c64695cc695294a873d9.jpg" },
        "alt" => { "type" => "text", "label" => "Description accessible", "default" => "Une scène d’entraide" },
        "caption" => { "type" => "text", "label" => "Légende", "default" => "Votre légende" }
      } },
      "button" => { "name" => "Bouton", "html" => '<section class="section builder-atomic builder-button"><div class="container"><a class="btn btn-deep" data-field="label" data-link="url" href="/contact">En savoir plus</a></div></section>', "fields" => {
        "label" => { "type" => "text", "label" => "Texte du bouton", "default" => "En savoir plus" },
        "url" => { "type" => "url", "label" => "Page à ouvrir", "default" => "/contact" }
      } },
      "divider" => { "name" => "Séparateur", "html" => '<section class="section builder-atomic builder-divider"><div class="container"><hr></div></section>', "fields" => {} },
      "blank-section" => { "name" => "Conteneur vide", "html" => '<section class="section builder-blank-section"><div class="container"></div></section>', "fields" => {} },
      "free-section" => { "name" => "Section libre", "html" => '<section class="section builder-free-section"><div class="container"><div class="builder-free-grid"><div><span class="eyebrow" data-field="kicker">Votre introduction</span><h2><span data-field="title">Construisez cette section</span></h2><p><span data-field="body">Modifiez chaque élément, l’image, le bouton, le fond et les animations.</span></p><a class="btn btn-deep" data-field="label" data-link="url" href="/contact">Votre action</a></div><img data-image="image" data-alt="alt" src="maquette/photo-1581578731548-c64695cc695294a873d9.jpg" alt="Une scène d’entraide"></div></div></section>', "fields" => {
        "kicker" => { "type" => "text", "label" => "Petit titre", "default" => "Votre introduction" },
        "title" => { "type" => "text", "label" => "Titre", "default" => "Construisez cette section" },
        "body" => { "type" => "text", "label" => "Texte", "default" => "Modifiez chaque élément, l’image, le bouton, le fond et les animations." },
        "label" => { "type" => "text", "label" => "Texte du bouton", "default" => "Votre action" },
        "url" => { "type" => "url", "label" => "Page à ouvrir", "default" => "/contact" },
        "image" => { "type" => "image", "label" => "Image", "default" => "maquette/photo-1581578731548-c64695cc695294a873d9.jpg" },
        "alt" => { "type" => "text", "label" => "Description accessible", "default" => "Une scène d’entraide" }
      } }
    )
  end
  def self.editable_templates = templates.except(*RETIRED_TEMPLATES)
  def self.page_paths(slug)
    paths = [ "/pages/#{slug}", "/decouvrir/#{slug}" ]
    paths << "/#{slug}" if (%w[communaute voyage-solidaire legal] + LEGACY_SEOS_PAGES).include?(slug)
    paths
  end
  def self.safe_url?(value)
    return false unless value.is_a?(String) && value.size <= 2000 && !value.match?(/[\s\\\x00-\x1f]/)
    return true if value.match?(/\A\/(?!\/)/) || value.match?(/\A#[a-zA-Z][\w-]*\z/)
    uri = URI.parse(value)
    uri.is_a?(URI::HTTPS) && uri.host.present? && uri.userinfo.nil?
  rescue URI::InvalidURIError
    false
  end
  def self.image?(value)
    value == "seos-logo.png" || reference.fetch("images").value?(value) || (value.is_a?(String) && value.match?(/\Aasset:\d+\z/) && StudioAsset.joins(:image_attachment).exists?(id: value.delete_prefix("asset:")))
  end
  def self.slides?(value)
    return false unless text?(value)
    slides = JSON.parse(value)
    slides.is_a?(Array) && slides.size.between?(1, 20) && slides.all? { |slide| slide.is_a?(Hash) && slide.keys.sort == %w[alt image label] && text?(slide["label"]) && slide["label"].present? && text?(slide["alt"]) && slide["alt"].present? && image?(slide["image"]) }
  rescue JSON::ParserError
    false
  end
  def self.text?(value) = value.is_a?(String) && value.size <= 15_000 && !value.include?("\u0000")
  def self.valid?(data)
    return false unless data.is_a?(Hash) && (data.keys - %w[pages header footer deleted_pages]).empty?
    deleted = data.fetch("deleted_pages", [])
    return false unless deleted.is_a?(Array) && deleted.size <= 50 && deleted.uniq == deleted && deleted.all? { |slug| slug.is_a?(String) && slug.match?(/\A[a-z][a-z0-9-]{0,70}\z/) && !%w[home accueil annonces listings].include?(slug) }
    return false unless data.fetch("pages", {}).is_a?(Hash)
    return false if (data.fetch("pages", {}).keys & deleted).any?
    %w[header footer].each do |area|
      next unless data.key?(area)
      chrome = data[area]
      return false unless chrome.is_a?(Hash) && (chrome.keys - CHROME.fetch(area).keys).empty?
      return false unless chrome.all? { |key, value| case key
                                                     when "logo" then image?(value)
                                                     when "links" then SiteNavigation.valid?(value)
                                                     when "managed_links" then value == true || value == false
                                                     else text?(value)
                                                     end }
      return false if chrome.any? { |key, value| key.end_with?("_label") && value.blank? }
      return false if chrome["logo"].present? && chrome["alt"].blank?
      if area == "footer" && chrome["managed_links"]
        urls = SiteNavigation.leaves(chrome.fetch("links", [])).map { |item| item.fetch("url") }
        return false unless (SiteNavigation.required_footer_paths - urls).empty?
      end
    end
    pages = data.fetch("pages", {})
    return false unless pages.is_a?(Hash) && pages.size <= 50
    pages.all? do |slug, page|
      next false unless slug.match?(/\A[a-z][a-z0-9-]{0,70}\z/) && page.is_a?(Hash) && (page.keys - %w[title blocks canvas]).empty? && text?(page["title"]) && page["title"].present? && page["blocks"].is_a?(Array) && page["blocks"].size <= 40
      next false if page.key?("canvas") && !SiteCanvasDocument.valid?(page["canvas"])
      identifiers = page["blocks"].flat_map do |block|
        children = block.is_a?(Hash) && block["children"].is_a?(Array) ? block["children"].filter_map { |child| child.is_a?(Hash) ? child["id"] : nil } : []
        block.is_a?(Hash) ? [ block["id"], *children ] : [ nil ]
      end
      identifiers.uniq.size == identifiers.size && page["blocks"].all? { |block| valid_block?(block) }
    end
  end
  def self.valid_block?(block)
    return false unless block.is_a?(Hash) && (block.keys - %w[id template values hidden separator placement style elements children]).empty? && block["id"].is_a?(String) && block["id"].match?(/\A[a-z0-9-]{1,50}\z/) && [ true, false, nil ].include?(block["hidden"])
    return false unless [ nil, "none", *ContentVersion::PRESETS ].include?(block["separator"]) && [ nil, "top", "bottom" ].include?(block["placement"])
    template = templates[block["template"]]
    return false unless SiteSectionStyle.valid?(block.fetch("style", {}))
    elements = block.fetch("elements", {})
    return false unless elements.is_a?(Hash) && template && elements.all? { |field, style| template["fields"].key?(field) && SiteSectionStyle.valid?(style) }
    children = block.fetch("children", [])
    return false unless children.is_a?(Array) && children.size <= 80 && children.filter_map { |child| child.is_a?(Hash) ? child["id"] : nil }.uniq.size == children.size && children.all? { |child| valid_element?(child) }
    values = block["values"]
    return false unless template && values.is_a?(Hash) && (values.keys - template["fields"].keys).empty?
    values.all? do |key, value|
      case template["fields"][key]["type"]
      when "slides" then slides?(value)
      when "video"
        value == "" || (safe_url?(value) &&
          (value.match?(%r{\A/medias/[1-9]\d{0,14}\z}) || value.match?(/\.(mp4|webm)(\?[^#]*)?\z/i)))
      when "height" then value.is_a?(String) && value.match?(/\A[0-9]{1,4}\z/) && value.to_i.between?(8, 1200)
      when "url" then safe_url?(value)
      when "image" then image?(value)
      else text?(value)
      end
    end && template["fields"].keys.grep(/\Aimage-/).all? { |key| values.fetch(key.sub("image-", "alt-"), template["fields"][key.sub("image-", "alt-")]["default"]).present? }
  end
  def self.valid_element?(element)
    return false unless element.is_a?(Hash) && (element.keys - %w[id template values style]).empty?
    return false unless element["id"].is_a?(String) && element["id"].match?(/\A[a-z0-9-]{1,50}\z/) && ATOMIC_TEMPLATES.include?(element["template"])
    template = templates[element["template"]]
    values = element["values"]
    return false unless template && values.is_a?(Hash) && (values.keys - template["fields"].keys).empty? && SiteSectionStyle.valid?(element.fetch("style", {}))
    values.all? do |key, value|
      case template["fields"][key]["type"]
      when "height" then value.is_a?(String) && value.match?(/\A[0-9]{1,4}\z/) && value.to_i.between?(8, 1200)
      when "url" then safe_url?(value)
      when "image" then image?(value)
      else text?(value)
      end
    end
  end
  def self.community_page
    { "title" => "La communauté", "blocks" => [
      { "id" => "community-intro", "template" => "don-0", "values" => {
        "text-0" => "La communauté", "text-1" => "Les petits gestes", "text-2" => "font les grands liens.",
        "text-3" => "SEOS réunit les personnes et les associations qui veulent s’entraider. Partagez vos savoir-faire, trouvez un coup de main et créez des liens, près de chez vous ou à distance.",
        "text-4" => "Découvrir les annonces", "link-0" => "/annonces" } },
      { "id" => "community-application", "template" => "community-app", "values" => {} },
      { "id" => "community-associations", "template" => "community-associations", "values" => {} }
    ] }
  end
  # Upgrade only the original menu item; preserve any administrator customization.
  def self.chrome(area, overrides = {})
    result = CHROME.fetch(area).merge(overrides).deep_dup
    if area == "header"
      result["links"].map! do |link|
        if link == { "label" => "L’association", "url" => "/associations" }
          { "label" => "La communauté", "url" => "/communaute" }
        else
          link
        end
      end
    end
    result
  end
  def self.home_page
    { "title" => "Accueil", "blocks" => 10.times.map { |index| { "id" => "home-#{index}", "template" => "home-#{index}", "values" => {} } } }
  end
  def self.default_page(slug)
    return { "title" => "Confiance et informations légales", "blocks" => [ { "id" => "legal-center", "template" => "legal-center", "values" => {} } ] } if slug == "legal"
    if %w[don echange points].include?(slug)
      template = slug == "echange" ? "exchange" : slug
      return { "title" => { "don" => "Le don", "echange" => "L’échange", "points" => "Les Points Services" }.fetch(slug), "blocks" => 2.times.map { |i| { "id" => "#{template}-#{i}", "template" => "#{template}-#{i}", "values" => {} } } }
    end
    if slug == "voyage-solidaire"
      return { "title" => "Voyage solidaire", "blocks" => [
        { "id" => "travel-intro", "template" => "travel-hero", "values" => {} },
        { "id" => "travel-list", "template" => "travel-missions", "values" => {} }
      ] }
    end
    return community_page if slug == "communaute"
    title = slug == "home" ? "Accueil" : ContentVersion.current("page", slug)&.title || slug.humanize
    content = ContentVersion.current("page", slug)
    blocks = content ? [ { "id" => "initial-#{slug}", "template" => "text", "values" => { "title" => title, "body" => [ content.summary, content.body ].compact.join("\n\n") } } ] : []
    { "title" => title, "blocks" => blocks }
  end
end
