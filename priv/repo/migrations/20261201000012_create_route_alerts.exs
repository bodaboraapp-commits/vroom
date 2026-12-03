defmodule VirtualStage.Repo.Migrations.CreateRouteAlerts do
  use Ecto.Migration

  def up do
    execute("""
    CREATE TABLE route_alerts (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      traveler_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      origin_name TEXT NOT NULL,
      origin_point GEOGRAPHY(Point, 4326) NOT NULL,
      destination_name TEXT NOT NULL,
      destination_point GEOGRAPHY(Point, 4326) NOT NULL,
      desired_time TIMESTAMPTZ NOT NULL,
      fulfilled BOOLEAN NOT NULL DEFAULT FALSE,
      inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )
    """)

    execute "CREATE INDEX route_alerts_fulfilled_time_index ON route_alerts (fulfilled, desired_time)"
    execute "CREATE INDEX route_alerts_traveler_id_index ON route_alerts (traveler_id)"
  end

  def down do
    execute "DROP TABLE route_alerts"
  end
end
