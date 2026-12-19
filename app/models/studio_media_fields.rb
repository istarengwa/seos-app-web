# The dynamic wrapper is retained by SiteCanvasDocument, unlike its generated
# children. Keep only the editorial form values here, not member testimonials.
class StudioMediaFields
  TESTIMONIAL_PREFIX = "data-studio-testimonial-"
  QUOTES = %w[quote-0 quote-1].freeze
  MEDIA_MODES = %w[auto image video].freeze
  VIDEO_ATTRIBUTE = "data-studio-video-src"

  class << self
    def video_url(value)
      value = value.to_s.strip
      return if value.blank? || value.bytesize > 2048 || value.match?(/[[:space:][:cntrl:]]/) || value.include?(92.chr)

      uri = URI.parse(value)
      if value.start_with?("/") && !value.start_with?("//") && uri.host.nil?
        value
      elsif uri.is_a?(URI::HTTPS) && uri.host.present? && uri.userinfo.nil?
        value
      end
    rescue URI::InvalidURIError
      nil
    end

    def testimonials(node, legacy)
      quotes = QUOTES.map do |key|
        node["#{TESTIMONIAL_PREFIX}#{key}"].to_s.strip.first(1000).presence
      end
      {
        quotes: quotes,
        mode: node["#{TESTIMONIAL_PREFIX}mode"].presence_in(MEDIA_MODES) || "auto",
        video: video_url(node["#{TESTIMONIAL_PREFIX}video"]),
        image: image_reference(node["#{TESTIMONIAL_PREFIX}image"]) || image_reference(legacy["image-0"]),
        alt: node["#{TESTIMONIAL_PREFIX}alt"].to_s.strip.first(180).presence || legacy["alt-0"],
        examples: legacy.values_at("example-quote-0", "example-quote-1")
      }
    end

    def image_reference(value)
      return unless value.is_a?(String)

      return value if value.match?(/\Aasset:[1-9]\d{0,14}\z/) && StudioAsset.joins(:image_attachment).exists?(id: value.delete_prefix("asset:"))
      value if value == "seos-logo.png" || SiteDesign.reference.fetch("images").value?(value)
    end
  end
end
