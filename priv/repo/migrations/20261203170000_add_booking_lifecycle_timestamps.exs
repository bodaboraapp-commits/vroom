defmodule VirtualStage.Repo.Migrations.AddBookingLifecycleTimestamps do
  use Ecto.Migration

  @moduledoc """
  Windowed marketplace KPIs need to know when a match was accepted and when the
  ride actually completed. Adds nullable lifecycle timestamps and backfills the
  best available approximation for existing rows so analytics never starts empty.

  These columns are `timestamp without time zone` while `updated_at` is
  `timestamptz`, so the backfill must convert explicitly with
  `AT TIME ZONE 'UTC'`: the Ecto `:utc_datetime_usec` type reads/writes naive
  UTC wall-clock values. Without the conversion PostgreSQL would use the
  server session time zone (e.g. Africa/Nairobi) and legacy rows would appear
  three hours in the future to the KPI window queries.
  """

  def up do
    alter table(:bookings) do
      add :accepted_at, :utc_datetime_usec
      add :completed_at, :utc_datetime_usec
    end

    execute(
      "UPDATE bookings SET accepted_at = (updated_at AT TIME ZONE 'UTC') WHERE accepted_at IS NULL AND status IN ('accepted', 'in_transit', 'completed')"
    )

    execute(
      "UPDATE bookings SET completed_at = (updated_at AT TIME ZONE 'UTC') WHERE completed_at IS NULL AND status = 'completed'"
    )

    create index(:bookings, [:accepted_at])
    create index(:bookings, [:completed_at])
  end

  def down do
    drop index(:bookings, [:completed_at])
    drop index(:bookings, [:accepted_at])

    alter table(:bookings) do
      remove :completed_at
      remove :accepted_at
    end
  end
end
