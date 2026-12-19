class StudioAsset < ApplicationRecord
  belongs_to :author, class_name: "User"
  has_one_attached :image
  def publicly_visible?
    settings = StudioVersion.current&.settings || {}
    legacy = settings.fetch("pages", {}).values.any? { |fields| fields["image"] == "asset:#{id}" }
    site = settings.fetch("site", {})
    chrome = %w[header footer].any? { |area| site.dig(area, "logo") == "asset:#{id}" }
    blocks = site.fetch("pages", {}).values.flat_map { |page| page.fetch("blocks") }.reject { |block| block["hidden"] }
    legacy || chrome || visible_in_canvas?(site) || blocks.any? { |block| block["values"].any? { |key, value| (key.start_with?("image-") && value == "asset:#{id}") || (key == "slides" && JSON.parse(value).any? { |slide| slide["image"] == "asset:#{id}" }) } }
  end

  private

  def visible_in_canvas?(site)
    return false unless image.attached?
    path = "/medias/#{image.attachment.id}"
    site.fetch("pages", {}).values.any? do |page|
      fragment = Nokogiri::HTML5.fragment(page.dig("canvas", "html").to_s)
      fragment.css("img[src], video[poster], .testimonial-grid[data-studio-testimonial-image]").any? do |node|
        reference = case node.name
        when "img" then node["src"] == path
        when "video" then node["poster"] == path
        else
          %w[image video].include?(node["data-studio-testimonial-mode"]) &&
            node["data-studio-testimonial-image"] == "asset:#{id}"
        end
        reference && ([ node ] + node.ancestors.to_a).none? { |parent| parent["data-app-feature"].present? && !AppFeatures.enabled?(parent["data-app-feature"]) }
      end
    end
  end
end
