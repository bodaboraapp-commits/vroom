defmodule VirtualStage.Repo.Migrations.AddLifecycleBackfillUtcRepair do
  use Ecto.Migration

  @moduledoc """
  Repairs rows backfilled by `20261203170000` before its `AT TIME ZONE 'UTC'`
  fix landed. That migration converted `timestamptz updated_at` into the naive
  lifecycle columns using the server session time zone (Africa/Nairobi on this
  machine), so legacy rows sat three hours ahead of the UTC wall-clock values
  that the Ecto `:utc_datetime_usec` fields (and the KPI window queries) expect.

  Only rows inserted before `20261203170000` ran are touched: rows written by
  the application after that migration already store naive UTC. Fresh databases
  have no such rows, so this migration is a no-op there.

  `schema_migrations.inserted_at` is itself naive UTC, so the comparison
  converts it back to a `timestamptz` explicitly.
  """

  def up do
    execute("""
    UPDATE bookings
    SET accepted_at = (updated_at AT TIME ZONE 'UTC')
    WHERE accepted_at IS NOT NULL
      AND inserted_at < (
        SELECT inserted_at AT TIME ZONE 'UTC'
        FROM schema_migrations
        WHERE version = 20261203170000
      )
    """)

    execute("""
    UPDATE bookings
    SET completed_at = (updated_at AT TIME ZONE 'UTC')
    WHERE completed_at IS NOT NULL
      AND inserted_at < (
        SELECT inserted_at AT TIME ZONE 'UTC'
        FROM schema_migrations
        WHERE version = 20261203170000
      )
    """)
  end

  def down do
    :ok
  end
end
