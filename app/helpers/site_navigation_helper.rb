module SiteNavigationHelper
  def visible_site_navigation(items)
    removed = (site_version&.deleted_pages || []).flat_map { |slug| SiteDesign.page_paths(slug) }
    SiteNavigation.visible(items) do |item|
      href = item.fetch("url")
      !removed.include?(href.split(/[?#]/, 2).first) && app_feature_link_visible?(href)
    end
  end

  def site_navigation_current?(url)
    path = url.split(/[?#]/, 2).first
    path.present? && (current_page?(path) || (path != "/" && request.path.start_with?("#{path}/")))
  end
end
