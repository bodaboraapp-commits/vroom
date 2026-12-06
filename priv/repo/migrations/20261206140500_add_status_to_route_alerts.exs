defmodule VirtualStage.Repo.Migrations.AddStatusToRouteAlerts do
  use Ecto.Migration

  def up do
    alter table(:route_alerts) do
      add :status, :string, default: "active", null: false
    end

    execute("UPDATE route_alerts SET status = 'fulfilled' WHERE fulfilled = TRUE")
    create index(:route_alerts, [:status])
  end

  def down do
    drop index(:route_alerts, [:status])

    alter table(:route_alerts) do
      remove :status
    end
  end
end
