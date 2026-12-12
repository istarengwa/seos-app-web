module PointRulesHelper
  POINT_REWARD_LABELS = {
    "welcome" => "Accueil terminé", "listing" => "Nouvelle annonce publiée", "responses" => "Trois demandes acceptées", "referral" => "Parrainage qualifié", "share" => "Partage validé", "chain" => "Preuve de chaîne validée",
    "chain_monthly_cap" => "Plafond mensuel des chaînes (PS)", "monthly_cap" => "Plafond mensuel de récompenses (PS)", "cycle_size" => "Échanges par série", "silver_after" => "Transferts pour atteindre Argent", "gold_after" => "Transferts pour atteindre Or"
  }.freeze

  def point_rule_changes(version)
    before = version.simulation["previous_configuration"] || (version.family == "engagement" ? PointRuleVersion::DEFAULT_ENGAGEMENT : PointRuleVersion::DEFAULT_VALUATION)
    return [ [ "Repère indicatif", point_rule_summary(before, "valuation"), point_rule_summary(version.configuration, "valuation") ] ] if version.family == "valuation" && before != version.configuration
    return [] unless version.family == "engagement"
    groups = { "cycle" => "Série d’échanges", "written" => "Témoignage écrit", "video" => "Témoignage vidéo" }
    levels = { "bronze" => "Bronze", "silver" => "Argent", "gold" => "Or" }
    version.configuration.flat_map do |key, value|
      if value.is_a?(Hash)
        value.map { |level, amount| [ "#{groups.fetch(key)} · #{levels.fetch(level)} (PS)", before.dig(key, level), amount ] }
      else
        [ [ POINT_REWARD_LABELS.fetch(key), before[key], value ] ]
      end
    end.reject { |_, previous, current| previous == current }
  end

  def point_rule_summary(configuration, family)
    if family == "valuation"
      rows = configuration.fetch("brackets")
      "#{rows.size} tranches · jusqu’à #{number_with_delimiter(rows.last['to_cents'] / 100)} € indicatifs · de #{rows.first['points_from']} à #{rows.last['points_to']} PS"
    else
      "Accueil : #{configuration['welcome']} PS · annonce : #{configuration['listing']} PS · parrainage : #{configuration['referral']} PS · plafond : #{configuration['monthly_cap']} PS/mois"
    end
  end
end
