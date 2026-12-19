namespace :studio do
  desc "Simuler l’ajout des six pages SEOS ; APPLY=1 exige SOURCE_ID et SOURCE_DIGEST"
  task legacy_pages_202612: :environment do
    apply = ENV["APPLY"] == "1"
    if apply && (ENV["SOURCE_ID"].blank? || ENV["SOURCE_DIGEST"].blank?)
      abort "Effectuez d’abord la simulation puis fournissez SOURCE_ID et SOURCE_DIGEST."
    end

    import = LegacyStudioPages202612.call(apply:, source_id: ENV["SOURCE_ID"], source_digest: ENV["SOURCE_DIGEST"])
    puts JSON.generate(import.to_h)
    abort "Aucune page importée : vérifiez le rapport." if %i[conflict skipped].include?(import.status)
  end
end
