class MediaController < ApplicationController
  def show
    attachment = ActiveStorage::Attachment.find(params[:id])
    record = attachment.record
    feature = { "Organization" => "associations", "VolunteerMission" => "voyage", "UserAchievement" => "quests", "Testimonial" => "testimonials" }[record.class.name]
    available = !feature || AppFeatures.enabled?(feature)
    available &&= AppFeatures.quest_available?(record.achievement) if record.is_a?(UserAchievement)
    raise ActiveRecord::RecordNotFound unless available || current_user&.super_admin?
    allowed = case record
    when StudioAsset then record.publicly_visible? || current_user&.permission?("content.manage") || current_user&.permission?("studio.preview")
    when Listing then record.publicly_visible? || ListingPolicy.new(current_user, record).update?
    when Profile then Profile.visible.exists?(id: record.id) || record.user == current_user
    when Organization then record.publicly_visible? || OrganizationPolicy.new(current_user, record).workspace? || current_user&.permission?("organizations.manage")
    when VolunteerMission then record.publicly_visible? || OrganizationPolicy.new(current_user, record.organization).workspace? || current_user&.permission?("missions.manage")
    when UserAchievement then record.user == current_user || current_user&.permission?("community.manage")
    when Testimonial then record.publicly_visible? || record.user == current_user || current_user&.permission?("community.manage")
    when PartnerEntry then true
    when Message then record.removed_at.nil? && record.service_request.participant?(current_user)
    end
    raise ActiveRecord::RecordNotFound unless allowed
    private_response
    response.headers["X-Content-Type-Options"] = "nosniff"
    video = record.is_a?(Testimonial)
    return send_video(attachment.blob) if video

    send_data attachment.blob.download, type: attachment.blob.content_type, disposition: "inline", filename: attachment.blob.filename.to_s
  end

  private

  def send_video(blob)
    response.headers["Accept-Ranges"] = "bytes"
    ranges = Rack::Utils.get_byte_ranges(request.headers["Range"], blob.byte_size) if request.headers["Range"].present?
    if ranges&.empty?
      response.headers["Content-Range"] = "bytes */#{blob.byte_size}"
      return head :range_not_satisfiable
    end

    options = { type: "video/mp4", disposition: "inline", filename: "temoignage.mp4" }
    if ranges&.one?
      range = ranges.first
      response.headers["Content-Range"] = "bytes #{range.begin}-#{range.end}/#{blob.byte_size}"
      return send_data blob.service.download_chunk(blob.key, range), **options, status: :partial_content
    end

    send_data blob.download, **options
  end
end
