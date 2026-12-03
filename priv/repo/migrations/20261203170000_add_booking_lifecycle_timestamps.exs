defmodule VirtualStage.Repo.Migrations.AddBookingLifecycleTimestamps do
  use Ecto.Migration

  @moduledoc """
  Windowed marketplace KPIs need to know when a match was accepted and when the
  ride actually completed. Adds nullable lifecycle timestamps and backfills the
  best available approximation for existing rows so analytics never starts empty.
  """

  def up do
    alter table(:bookings) do
      add :accepted_at, :utc_datetime_usec
      add :completed_at, :utc_datetime_usec
    end

    execute(
      "UPDATE bookings SET accepted_at = updated_at WHERE accepted_at IS NULL AND status IN ('accepted', 'in_transit', 'completed')"
    )

    execute(
      "UPDATE bookings SET completed_at = updated_at WHERE completed_at IS NULL AND status = 'completed'"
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
