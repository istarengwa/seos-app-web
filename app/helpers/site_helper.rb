module SiteHelper
  PAGE_NAMES = { "legal" => "Confiance et informations légales", "voyage-solidaire" => "Voyage solidaire", "communaute" => "La communauté", "home" => "Accueil", "don" => "Le don", "echange" => "L’échange", "points" => "Les Points Services", "fonctionnement" => "Comment ça marche ?" }.freeze
  SECTION_NAMES = { "legal-center" => "Centre de confiance et documents légaux", "travel-hero" => "Voyage solidaire : présentation", "travel-missions" => "Voyage solidaire : missions et filtre", "spacer" => "Espace", "heading" => "Titre", "paragraph" => "Texte", "image" => "Image", "button" => "Bouton", "divider" => "Séparateur", "blank-section" => "Conteneur vide", "free-section" => "Section préconfigurée libre", "community-app" => "La communauté : l’application", "community-associations" => "La communauté : les associations", "community-support" => "La communauté : participer", "home-0" => "Grande présentation avec photo", "home-1" => "Les trois façons de s’entraider", "home-2" => "Catégories d’annonces", "home-3" => "Annonces récentes", "home-4" => "La chaîne d’entraide", "home-5" => "Présentation de SEOS", "home-6" => "Témoignages de membres", "home-7" => "Confiance et sécurité", "home-8" => "La communauté francophone", "home-9" => "Invitation à nous rejoindre", "home-10" => "Soutenir SEOS", "don-0" => "Présentation du don", "don-1" => "Le don en trois étapes", "exchange-0" => "Présentation de l’échange", "exchange-1" => "L’échange en trois étapes", "points-0" => "Présentation des Points Services", "points-1" => "Les Points Services en trois étapes", "text" => "Texte et bouton" }.freeze
  COLOR_NAMES = { "deep" => "Bleu principal", "seos" => "Bleu des liens et accents", "turq" => "Turquoise", "gold" => "Doré des boutons", "cream" => "Fond des pages", "mist" => "Fond des encadrés", "ink" => "Textes principaux", "muted" => "Textes secondaires", "line" => "Bordures", "white" => "Surfaces claires", "danger" => "Alertes", "ok" => "Confirmations", "footer" => "Fond du bas de page" }.freeze
  def site_page_name(slug, version = nil) = version&.site&.dig("pages", slug, "title") || PAGE_NAMES.fetch(slug, slug.humanize)
  def site_section_name(key) = SECTION_NAMES.fetch(key)
  def site_section_description(key)
    return "Un conteneur entièrement vide dans lequel déposer vos propres éléments." if key == "blank-section"
    return "Une zone complète à construire avec titre, texte, image et bouton." if key == "free-section"
    return { "heading" => "Un titre indépendant.", "paragraph" => "Un bloc de texte indépendant.", "image" => "Une image avec description et légende.", "button" => "Un bouton et sa destination.", "divider" => "Une séparation visuelle.", "spacer" => "Un espace dont vous choisissez la hauteur." }.fetch(key) if %w[heading paragraph image button divider spacer].include?(key)
    return "Les annonces visibles du site s’affichent ici automatiquement." if key == "home-3"
    return "Les témoignages acceptés et publiés s’affichent ici automatiquement." if key == "home-6"
    return "Les catégories disponibles s’affichent ici automatiquement." if key == "home-2"
    return "Un titre et un texte à écrire librement. Vous pouvez ajouter un bouton si besoin." if key == "text"
    return "Une grande introduction avec un titre, une photo et un bouton pour orienter les visiteurs." if key.end_with?("-0")
    "Une présentation prête à adapter : personnalisez ses textes, ses images et ses liens."
  end
  def site_token_choices(key, values)
    values.map do |value|
      label = case key
      when "motion" then { "none" => "Aucune animation", "subtle" => "Mouvements doux", "standard" => "Mouvements normaux" }.fetch(value)
      when "wave-shape" then { "wave" => "Vague", "curve" => "Courbe", "diagonal" => "Diagonale", "flat" => "Ligne droite" }.fetch(value)
      when "shadow" then value == "none" ? "Sans ombre" : "Ombre douce"
      when "font-body", "font-heading" then value.split(",").first == "system-ui" ? "Police de l’appareil" : value.split(",").first
      when "wave-speed" then "Un mouvement toutes les #{value.delete_suffix('s')} secondes"
      when "wave-angle" then { "-12deg" => "Forte inclinaison vers la gauche", "-6deg" => "Légère inclinaison vers la gauche", "0deg" => "Horizontale", "6deg" => "Légère inclinaison vers la droite", "12deg" => "Forte inclinaison vers la droite" }.fetch(value)
      else [ "Très léger", "Léger", "Prononcé", "Très prononcé" ][values.index(value)]
      end
      [ label, value ]
    end
  end
  def site_review_changes(version, live)
    before = live&.settings || {}
    changes = []
    version.legal_documents.each_value { |document| changes << "Document légal : #{document['title']}" }
    old_pages = before.dig("site", "pages") || {}
    new_pages = version.site.fetch("pages", {})
    (old_pages.keys | new_pages.keys).each do |slug|
      changes << "Page : #{site_page_name(slug, version)}" if old_pages[slug] != new_pages[slug]
    end
    (version.deleted_pages - (live&.deleted_pages || [])).each { |slug| changes << "Page supprimée : #{site_page_name(slug, live)}" }
    %w[header footer].each do |area|
      changes << (area == "header" ? "Haut du site : logo et menu" : "Bas du site : informations et liens") if before.dig("site", area) != version.site[area]
    end
    changes << "Couleurs et apparence de l’ensemble du site" if before.fetch("tokens", {}) != version.tokens
    changes << "Autres textes et présentations enregistrés" if before.fetch("pages", {}) != version.settings.fetch("pages", {}) || version.settings["editorial_resets"].present?
    changes
  end
  def site_image_options(assets)
    [ [ "Logo SEOS", "seos-logo.png" ] ] + assets.map { |asset| [ "Image importée ##{asset.id}", "asset:#{asset.id}" ] } + SiteDesign.reference["images"].values.uniq.each_with_index.map { |path, i| [ "Maquette — photo #{i + 1}", path ] }
  end
  def site_canvas_html(page)
    doc = Nokogiri::HTML5.fragment(SiteCanvasDocument.sanitize_html(page.dig("canvas", "html")))
    blocks = page.fetch("blocks", [])
    restore_legacy_presentation_source(doc, blocks)
    restore_legacy_listing_help(doc)
    dynamic = {
      "home-2" => [ ".category-grid", "site/categories" ],
      "home-3" => [ ".ad-grid", "site/listings" ],
      "home-6" => [ ".testimonial-grid", "site/testimonials" ]
    }
    dynamic.each do |template_key, (selector, partial)|
      block = blocks.find { |item| item["template"] == template_key } || { "values" => {} }
      slots = doc.css(selector)
      next if slots.empty?
      values = SiteDesign.templates.fetch(template_key).fetch("fields").transform_values { |field| field["default"] }.merge(block.fetch("values", {}))
      slots.each do |slot|
        if template_key == "home-6"
          render_testimonial_slot(slot, values)
        else
          slot.inner_html = render(partial, section_values: values)
        end
      end
    end
    doc.css(".travel-missions-slot").each do |slot|
      block = blocks.find { |item| item["template"] == "travel-missions" } || { "id" => "travel-missions", "values" => {} }
      values = SiteDesign.templates.fetch("travel-missions").fetch("fields").transform_values { |field| field["default"] }.merge(block.fetch("values", {}))
      slot.inner_html = render("volunteer_missions/catalogue", values: values, block_id: block["id"])
    end
    doc.css(".legal-tabs-slot").each do |slot|
      block = blocks.find { |item| item["template"] == "legal-center" } || { "id" => "legal-center", "values" => {} }
      values = SiteDesign.templates.fetch("legal-center").fetch("fields").transform_values { |field| field["default"] }.merge(block.fetch("values", {}))
      slot.inner_html = render("contents/legal_tabs", values: values, block_id: block["id"])
    end
    chain_slots = doc.css(".chain-home-grid")
    if chain_slots.any?
      chains = HelpChain.where(featured_on_home: true, status: "active").includes(chain_services: [ :chain_rewards, { provider: :profile, beneficiary: :profile } ]).order(updated_at: :desc).limit(3)
      chain_slots.each { |slot| slot.inner_html = chains.map { |chain| render("shared/chain_timeline", chain: chain) }.join }
    end
    app_feature_markup(doc.to_html, blocks: blocks)
  end
  def site_token_label(key)
    { "radius" => "Arrondi général", "font-body" => "Police des textes", "font-heading" => "Police des titres", "motion" => "Animations du site", "button-radius" => "Arrondi des boutons", "card-radius" => "Arrondi des cartes", "section-space" => "Espacement des sections", "wave-height" => "Hauteur des vagues", "wave-speed" => "Durée d’un cycle de vague", "wave-amplitude" => "Amplitude des vagues", "wave-angle" => "Angle des vagues", "wave-roundness" => "Arrondi des vagues", "wave-shape" => "Forme des vagues", "shadow" => "Ombre des cartes" }.fetch(key)
  end
  def site_version = @studio_version || (@published_site_version ||= StudioVersion.current)
  def site_chrome(area) = site_version&.chrome(area) || SiteDesign::CHROME.fetch(area)
  def site_image_path(value)
    value.start_with?("asset:") ? media_path(StudioAsset.find(value.delete_prefix("asset:")).image.attachment) : image_path(value)
  end
  def maquette_html(html, block: nil, secondary_heading: false)
    doc = Nokogiri::HTML.fragment(html)
    doc.css("h1").each { |node| node.name = "h2" } if secondary_heading
    if block
      doc.css(".yoga-separator").remove
      doc.css(".hero-organic-cut,.page-hero-organic-cut,.public-hero-wave,.hero-wave").remove if block.key?("separator")
      fields = SiteDesign.templates.fetch(block["template"]).fetch("fields")
      values = fields.transform_values { |field| field["default"] }.merge(block["values"])
      doc.css("[data-field]").each do |node|
        value = values.fetch(node["data-field"])
        # Keep the source spacing between adjacent parts of a title after editing.
        leading = value.match?(/\A\s/) ? "" : node.text[/\A\s*/]
        trailing = value.match?(/\s\z/) ? "" : node.text[/\s*\z/]
        node.content = "#{leading}#{value}#{trailing}"
      end
      doc.css("[data-link]").each { |node| node["href"] = values.fetch(node["data-link"]) }
      doc.css("[data-image]").each { |node| node["src"] = values.fetch(node["data-image"]); node["alt"] = values.fetch(node["data-alt"]) }
      if block["template"] == "home-0"
        hero = doc.at_css(".hero")
        hero["data-controller"] = "hero-carousel"
        slides = JSON.parse(values["slides"])
        # Retain existing photo/text customizations until slides are explicitly edited.
        unless block["values"].key?("slides")
          slides.each_with_index { |slide, i| slide["image"] = values["image-#{i}"]; slide["alt"] = values["alt-#{i}"] }
          slides.first["label"] = values["text-0"]
        end
        doc.at_css(".hero-media").inner_html = render("site/hero_slides", slides: slides)
        label = doc.at_css(".hero-label [data-field='text-0']")
        label["data-hero-carousel-target"] = "label"
        label.content = slides.first["label"]
        link = doc.at_css('[data-link="link-1"]')
        link["href"] = "/#presentation" if link["href"] == "/decouvrir/fonctionnement"
        link["data-turbo"] = "false" if link["href"] == "/#presentation"
      end
      doc.at_css(".chain-example-steps")["data-controller"] = "chain-path" if block["template"] == "home-4"
      if block["template"] == "home-5"
        frame = doc.at_css(".video-testimonial")
        frame.inner_html = render("site/presentation_video", values: values)
      end
      identifiers = doc.css("[id]").to_h { |node| [ node["id"], "#{block['id']}-#{node['id']}" ] }
      doc.css("*").each do |node|
        node.attribute_nodes.each do |attribute|
          attribute.value = attribute.value.gsub(/url\(#([^)]+)\)/) { "url(##{identifiers.fetch(Regexp.last_match(1), Regexp.last_match(1))})" }
        end
        node["id"] = identifiers.fetch(node["id"]) if node["id"]
      end
    end
    if block && block["template"] == "home-5" && !@presentation_anchor_used
      doc.at_css("section")["id"] = "presentation"
      @presentation_anchor_used = true
    end
    doc.css("template").remove unless @visual_preview
    doc.css("img").each { |node| node["src"] = site_image_path(node["src"]); node["loading"] = "lazy" }
    slots = { "home-2" => [ ".category-grid", "categories" ], "home-3" => [ ".ad-grid", "listings" ], "home-6" => [ ".testimonial-grid", "testimonials" ] }
    if block && (slot = slots[block["template"]])
      if block["template"] == "home-6"
        render_testimonial_slot(doc.at_css(slot.first), values)
      else
        doc.at_css(slot.first).inner_html = render("site/#{slot.last}", section_values: values)
      end
    end
    if block && block["template"] == "travel-missions"
      doc.at_css(".travel-missions-slot").inner_html = render("volunteer_missions/catalogue", values: values, block_id: block["id"])
    end
    if block && block["template"] == "legal-center"
      doc.at_css(".legal-center-heading")["id"] = "legal-introduction"
      doc.at_css(".legal-tabs-slot").inner_html = render("contents/legal_tabs", values: values, block_id: block["id"])
    end
    # All markup comes from the checked-in reference. User values enter through text/attribute setters.
    root = doc.at_css("section,article,div")
    root["data-app-feature"] = AppFeatures::TEMPLATES[block["template"]] if root && block && AppFeatures::TEMPLATES.key?(block["template"])
    app_feature_markup(doc.to_html)
  end

  def restore_legacy_listing_help(doc)
    # Repair the original, dead guide CTA in existing versions without changing stored drafts.
    # An edited label, destination, or answer remains the editor's choice.
    doc.css('[data-seos-legacy="service-exchanges"] .exchanges-faq__answer a[href="/#presentation"]').each do |link|
      paragraph = link.parent.element_children.find { |node| node.name == "p" }
      next unless link.text.squish == "Consulter le guide"
      next unless paragraph&.text&.squish == "Toutes les réponses sont disponibles dans notre guide."

      paragraph.content = "Connectez-vous, puis choisissez ce que vous souhaitez proposer ou demander. Vous pourrez vérifier votre annonce avant de la publier."
      link["href"] = new_account_listing_path
      link.content = "Commencer une annonce"
    end
  end

  def restore_legacy_presentation_source(doc, blocks)
    videos = doc.css(".video-testimonial > video")
    sources = blocks.filter_map do |block|
      StudioMediaFields.video_url(block.dig("values", "video-url")) if block["template"] == "home-5"
    end.uniq
    return unless videos.size == 1 && sources.size == 1

    video = videos.first
    return if video.key?(StudioMediaFields::VIDEO_ATTRIBUTE) || video["src"].present? || video.at_css("source[src]")

    video["src"] = sources.first
    video[StudioMediaFields::VIDEO_ATTRIBUTE] = sources.first
    video["preload"] = "metadata"
  end

  def render_testimonial_slot(slot, values)
    editorial = StudioMediaFields.testimonials(slot, values)
    slot.inner_html = render("site/testimonials", editorial: editorial)
    return unless @feature_editor

    # These are inputs' legacy placeholders, not overrides. The individual
    # published members' cards remain server-managed.
    %w[example-quote-0 example-quote-1 image-0 alt-0].each do |key|
      slot["data-studio-testimonial-default-#{key}"] = values[key]
    end
  end
end
