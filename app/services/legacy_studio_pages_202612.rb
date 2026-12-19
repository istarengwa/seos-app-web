# Imports private, versioned Studio documents. Never mutates an existing row or publishes.
class LegacyStudioPages202612
  SLUGS = SiteDesign::LEGACY_SEOS_PAGES
  DIRECTORY = Rails.root.join("db/data/seos_legacy_202612")
  ACTION = "studio.import_legacy_pages_202612"
  NAVIGATION_ACTION = "studio.link_legacy_pages_202612"
  NAME = "Ancien site SEOS — six pages à vérifier"
  InputError = Class.new(StandardError)
  Result = Data.define(:status, :source_id, :source_digest, :draft_id, :slugs, :reason) do
    def to_h = super.compact
  end

  def self.call(apply: false, source_id: nil, source_digest: nil)
    new(apply:, source_id:, source_digest:).call
  end

  def initialize(apply:, source_id:, source_digest:)
    @apply, @source_id, @source_digest = apply, source_id.presence, source_digest.presence
    raise InputError, "Fournissez à la fois SOURCE_ID et SOURCE_DIGEST, ou ni l’un ni l’autre." if !!@source_id != !!@source_digest
  end

  def call
    # Prepare and validate the local, immutable transport documents before taking a DB lock.
    payload = read_payload
    StudioVersion.transaction(requires_new: true) do
      lock_studio_writes if @apply
      inspect_and_import(payload)
    end
  rescue ActiveRecord::LockWaitTimeout, ActiveRecord::QueryCanceled, ActiveRecord::Deadlocked
    Result.new(:skipped, nil, nil, nil, [], "Studio occupé ; réessayez l’import ciblé après vérification.")
  rescue InputError, ActiveRecord::RecordInvalid, JSON::ParserError, Errno::ENOENT, KeyError => error
    # No detailed payload/data in migration or application logs.
    Result.new(:skipped, nil, nil, nil, [], error.is_a?(InputError) ? error.message : "Le lot ou sa base n’a pas passé la validation Studio.")
  end

  private

  def read_payload
    SLUGS.to_h do |slug|
      page = JSON.parse(DIRECTORY.join("#{slug}.json").read)
      canvas = page.fetch("canvas")
      canvas["html"] = SiteCanvasDocument.sanitize_html(canvas["html"])
      canvas["css"] = SiteCanvasDocument.sanitize_css(canvas["css"])
      unless SiteDesign.valid?("pages" => { slug => page }) && canvas["css"].present? &&
          Nokogiri::HTML5.fragment(canvas["html"]).css("h1").size == 1
        raise InputError, "Document Studio invalide pour #{slug}."
      end
      [ slug, page ]
    end
  end

  def lock_studio_writes
    connection = StudioVersion.connection
    # PostgreSQL is the production adapter. This brief lock conflicts with writes,
    # not public reads. The timeout rolls back the entire import, not a page at a time.
    return unless connection.adapter_name == "PostgreSQL"

    connection.execute("SET LOCAL lock_timeout = '2s'")
    connection.execute("SET LOCAL statement_timeout = '5s'")
    connection.execute("LOCK TABLE studio_versions IN SHARE ROW EXCLUSIVE MODE")
    connection.execute("LOCK TABLE content_versions IN SHARE ROW EXCLUSIVE MODE")
  end

  def inspect_and_import(payload)
    # A previous success is remembered even if a human later modifies/removes the
    # imported draft. Reissuing the same deploy never recreates it.
    receipt = AuditLog.find_by(action: ACTION, target_type: StudioVersion.name)
    finished = AuditLog.find_by(action: NAVIGATION_ACTION, target_type: StudioVersion.name)
    finished ||= receipt if receipt&.metadata&.fetch("to", nil) == "navigation_v1"
    if finished
      return Result.new(:already_imported, finished.metadata["from"], nil, finished.target_id, SLUGS, nil)
    end
    if receipt && @apply && !@source_id
      return Result.new(:skipped, nil, nil, nil, [], "Épinglez la bonne copie Studio avant d’ajouter les liens.")
    end

    live = StudioVersion.current
    eligible = User.super_admin.active.where.not(confirmed_at: nil)
    drafts = StudioVersion.where(status: %w[draft validated], author: eligible)
    drafts = drafts.where("created_at > ?", live.published_at) if live&.published_at

    if @source_id
      base = StudioVersion.find_by(id: @source_id)
      unless base && base.digest == @source_digest &&
          ((base == live && !drafts.exists?) || drafts.where(author_id: base.author_id).order(id: :desc).first == base)
        return Result.new(:skipped, nil, nil, nil, [], "La version Studio a changé depuis la simulation.")
      end
    else
      owners = drafts.distinct.limit(2).pluck(:author_id)
      if owners.length > 1
        return Result.new(:skipped, nil, nil, nil, [], "Plusieurs espaces Studio actifs ; vérifiez et épinglez la bonne révision.")
      end
      base = owners.empty? ? live : drafts.where(author_id: owners.first).order(id: :desc).first
      return Result.new(:skipped, nil, nil, nil, [], "Aucune version Studio existante.") unless base
    end

    # An old receipt authorizes a navigation-only proposal. Never recreate
    # removed pages or overwrite edited versions of the six archives.
    if receipt
      existing = base.site.fetch("pages", {})
      unless SLUGS.all? { |slug| existing.key?(slug) && !base.deleted_pages.include?(slug) }
        return result(:skipped, base, [], "Les six pages doivent être présentes dans cette copie pour ajouter leurs liens.")
      end

      settings = SiteNavigation.add_legacy_pages(base.settings)
      return result(:already_present, base, SLUGS) if settings == base.settings

      return propose(base, eligible, settings, SLUGS, action: NAVIGATION_ACTION, receipt:)
    end

    # Later drafts can be based on an earlier publication. Published target
    # content must never disappear when this combined draft is later reviewed.
    conflicts = []
    [ base, live ].compact.uniq.each do |version|
      conflicts.concat(page_conflicts(version, payload))
    end
    # Studio keeps historical drafts. Warn on a retouched corresponding page
    # even in an independent draft; the source itself remains untouched.
    conflict_candidates(base, live).find_each do |version|
      conflicts.concat(page_conflicts(version, payload))
    end
    conflicts.concat(ContentVersion.where(kind: "page", slug: SLUGS).distinct.pluck(:slug))
    conflicts = (SLUGS & conflicts)
    return result(:conflict, base, conflicts, "Pages existantes différentes ou supprimées : rien n’a été importé.") if conflicts.any?

    existing = base.site.fetch("pages", {})
    missing = SLUGS.reject { |slug| existing.key?(slug) }
    settings = base.settings.deep_dup
    settings["site"] ||= {}
    settings["site"]["pages"] ||= {}
    missing.each { |slug| settings["site"]["pages"][slug] = payload.fetch(slug) }
    settings = SiteNavigation.add_legacy_pages(settings)
    return result(:already_present, base, SLUGS) if settings == base.settings

    propose(base, eligible, settings, missing.presence || SLUGS, action: ACTION)
  end

  def propose(base, eligible, settings, slugs, action:, receipt: nil)
    actor = eligible.find_by(id: base.author_id)
    unless actor
      actors = eligible.order(:id).limit(2).to_a
      return result(:skipped, base, [], "L’administrateur Studio à qui attribuer le brouillon est indéterminé.") unless actors.length == 1

      actor = actors.first
    end

    name = receipt ? "Ancien site SEOS — navigation à vérifier" : NAME
    proposal = StudioVersion.new(author: actor, settings:, name:, status: "draft")
    proposal.validate!
    return result(:ready, base, slugs) unless @apply

    proposal.save!
    metadata = { "from" => base.id, "to" => "navigation_v1" }
    AuditLog.create!(actor:, target: proposal, action:, reason: "Copie privée des pages et de la navigation SEOS (archive 2026-12)", metadata:)
    Result.new(:imported, base.id, base.digest, proposal.id, slugs, nil)
  end

  def conflict_candidates(base, live)
    versions = StudioVersion.where(status: %w[draft validated]).where.not(id: [ base.id, live&.id ].compact)
    adapter = StudioVersion.connection.adapter_name
    clauses = SLUGS.map do |slug|
      case adapter
      when "PostgreSQL" then "jsonb_extract_path(settings::jsonb, 'site', 'pages', '#{slug}') IS NOT NULL"
      when "SQLite" then "json_type(settings, '$.site.pages.#{slug}') IS NOT NULL"
      end
    end
    return versions if clauses.any?(&:nil?)

    tombstones = adapter == "PostgreSQL" ?
      "jsonb_array_length(coalesce(jsonb_extract_path(settings::jsonb, 'site', 'deleted_pages'), '[]'::jsonb)) > 0" :
      "json_array_length(settings, '$.site.deleted_pages') > 0"
    versions.where((clauses + [ tombstones ]).join(" OR "))
  end

  def page_conflicts(version, payload)
    existing = version.site.fetch("pages", {})
    SLUGS.select { |slug| version.deleted_pages.include?(slug) || (existing.key?(slug) && existing[slug] != payload.fetch(slug)) }
  end

  def result(status, base, slugs, reason = nil)
    Result.new(status, base.id, base.digest, nil, slugs, reason)
  end
end
