defmodule VirtualStage.Repo.Migrations.AddStageLifecycleStatuses do
  use Ecto.Migration

  def up do
    execute "ALTER TABLE trips DROP CONSTRAINT IF EXISTS trips_status_check"

    execute """
    ALTER TABLE trips ADD CONSTRAINT trips_status_check
      CHECK (status IN (
        'pending_activation', 'open', 'full', 'in_progress',
        'closed', 'completed', 'cancelled', 'expired'
      ))
    """

    create index(:trips, [:status, :departure_time], name: :trips_status_departure_time_index)
  end

  def down do
    drop index(:trips, [:status, :departure_time], name: :trips_status_departure_time_index)

    execute "ALTER TABLE trips DROP CONSTRAINT IF EXISTS trips_status_check"

    execute """
    ALTER TABLE trips ADD CONSTRAINT trips_status_check
      CHECK (status IN ('pending_activation', 'open', 'full', 'in_progress', 'completed', 'cancelled'))
    """
  end
end
