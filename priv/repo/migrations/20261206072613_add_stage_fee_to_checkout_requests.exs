defmodule VirtualStage.Repo.Migrations.AddStageFeeToCheckoutRequests do
  use Ecto.Migration

  def up do
    execute "ALTER TABLE mpesa_checkout_requests DROP CONSTRAINT IF EXISTS mpesa_checkout_requests_purpose_check"

    execute """
    ALTER TABLE mpesa_checkout_requests ADD CONSTRAINT mpesa_checkout_requests_purpose_check
      CHECK (purpose IN ('wallet_topup', 'traveler_fee', 'driver_fee', 'stage_fee'))
    """

    alter table(:mpesa_checkout_requests) do
      add :trip_id, references(:trips, type: :uuid, on_delete: :nilify_all)
    end
  end

  def down do
    alter table(:mpesa_checkout_requests) do
      remove :trip_id
    end

    execute "ALTER TABLE mpesa_checkout_requests DROP CONSTRAINT IF EXISTS mpesa_checkout_requests_purpose_check"

    execute """
    ALTER TABLE mpesa_checkout_requests ADD CONSTRAINT mpesa_checkout_requests_purpose_check
      CHECK (purpose IN ('wallet_topup', 'traveler_fee', 'driver_fee'))
    """
  end
end
