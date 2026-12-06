defmodule VirtualStage.Repo.Migrations.BookingReconciliationGuards do
  use Ecto.Migration

  @moduledoc """
  Audit + reconciliation fields for the rider-cancellation and late-M-Pesa paths:

  - `cancelled_by` records who ended a booking (`traveler`, `driver`, `system`,
    `expiry`, `stage`).
  - `cancelled_at` timestamps the cancellation so refunds/reconciliation can be
    reasoned about without relying on `updated_at`.
  """

  def change do
    alter table(:bookings) do
      add :cancelled_by, :string
      add :cancelled_at, :utc_datetime_usec
    end

    create index(:bookings, [:traveler_id, :status])
  end
end
