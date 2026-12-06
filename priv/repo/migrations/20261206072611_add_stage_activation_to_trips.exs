defmodule VirtualStage.Repo.Migrations.AddStageActivationToTrips do
  use Ecto.Migration

  def up do
    execute "ALTER TABLE trips DROP CONSTRAINT IF EXISTS trips_status_check"

    execute """
    ALTER TABLE trips ADD CONSTRAINT trips_status_check
      CHECK (status IN ('pending_activation', 'open', 'full', 'in_progress', 'completed', 'cancelled'))
    """

    alter table(:trips) do
      add :stage_fee_paid_kes, :decimal, precision: 10, scale: 2, null: false, default: 0.00
      add :stage_payment_source, :string
      add :stage_fee_checkout_id, :string
    end
  end

  def down do
    alter table(:trips) do
      remove :stage_fee_paid_kes
      remove :stage_payment_source
      remove :stage_fee_checkout_id
    end

    execute "ALTER TABLE trips DROP CONSTRAINT IF EXISTS trips_status_check"

    execute """
    ALTER TABLE trips ADD CONSTRAINT trips_status_check
      CHECK (status IN ('open', 'full', 'in_progress', 'completed', 'cancelled'))
    """
  end
end
