class StageLegacySeosPages202612 < ActiveRecord::Migration[8.1]
  # Rails' migration ledger marks the deployment hook as run. A separate, app-
  # level receipt also protects against accidental manual replays.
  disable_ddl_transaction!

  def up
    result = LegacyStudioPages202612.call(
      apply: true,
      source_id: ENV["SEOS_LEGACY_SOURCE_ID"],
      source_digest: ENV["SEOS_LEGACY_SOURCE_DIGEST"]
    )
    say(JSON.generate({ task: "studio.legacy_pages_202612", **result.to_h }))
  rescue LegacyStudioPages202612::InputError => error
    say(JSON.generate(task: "studio.legacy_pages_202612", status: "skipped", reason: error.message))
  end

  def down
    # Keep a version a human may already have edited, forked or published.
  end
end
