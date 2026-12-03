defmodule VirtualStage.Repo.Migrations.UpgradeObanToV14 do
  use Ecto.Migration

  # The Oban jobs table was first created at version 12 while the dependency
  # resolved to a newer version that requires 14. Fresh databases get 14 from
  # AddObanJobs; this migration upgrades databases created before that change.
  def up do
    Oban.Migration.up(version: 14)
  end

  def down do
    Oban.Migration.down(version: 12)
  end
end
