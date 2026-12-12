class StudioSectionTemplate < ApplicationRecord
  belongs_to :author, class_name: "User"
  scope :available, -> { where(archived_at: nil) }
  normalizes :name, with: ->(value) { value.strip.squish }
  normalizes :feature, with: ->(value) { value.presence }
  before_validation { self.name_key = name.to_s.unicode_normalize(:nfc).downcase }
  validates :name, presence: true, length: { maximum: 100 }
  validates :name_key, uniqueness: { conditions: -> { where(archived_at: nil) }, unless: :archived_at? }
  validates :description, length: { maximum: 500 }
  validates :feature, inclusion: { in: ->(_record) { AppFeatures::DEFINITIONS.keys } }, allow_nil: true
  before_validation :normalize_document
  validate :section_document

  def as_library_item
    { id: id, name: name, description: description, feature: feature, lock_version: lock_version, archived: archived_at.present?, document: archived_at? ? nil : document }
  end

  private

  def normalize_document
    return unless SiteCanvasDocument.valid?(document)
    fragment = Nokogiri::HTML5.fragment(SiteCanvasDocument.sanitize_html(document["html"]))
    fragment.css("*").each do |node|
      node.attribute_nodes.each do |attribute|
        node.remove_attribute(attribute.name) if attribute.name.start_with?("data-gjs-") || %w[data-studio-block data-studio-page data-studio-chrome data-app-feature-disabled data-studio-template-instance data-studio-template-id].include?(attribute.name)
      end
    end
    root = fragment.element_children.first
    root&.remove_attribute("data-app-feature")
    root["data-app-feature"] = feature if root && feature.present?
    self.document = { "version" => 1, "html" => fragment.to_html, "css" => SiteCanvasDocument.sanitize_css(document["css"]) }
  end

  def section_document
    unless SiteCanvasDocument.valid?(document)
      errors.add(:document, "doit contenir une section valide, de moins de 750 Ko et 250 Ko de styles")
      return
    end
    fragment = Nokogiri::HTML5.fragment(document["html"])
    roots = fragment.element_children
    unless roots.size == 1 && %w[section article div aside].include?(roots.first.name) && fragment.children.none? { |node| node.text? && node.text.strip.present? }
      errors.add(:document, "doit contenir une seule section")
    end
    ids = fragment.css("[id]").map { |node| node["id"] }
    errors.add(:document, "contient des identifiants invalides") unless ids.uniq.size == ids.size && ids.all? { |id| id.match?(/\A[a-zA-Z][\w-]{0,100}\z/) }
    errors.add(:document, "contient une fonctionnalité inconnue") if fragment.css("[data-app-feature]").any? { |node| !AppFeatures::DEFINITIONS.key?(node["data-app-feature"]) }
  end
end
