defmodule VirtualStage.Repo.Migrations.AddAdminDashboardIndexes do
  use Ecto.Migration

  @moduledoc """
  Read-path indexes for the admin console (`VirtualStage.Admin`) and the
  platform analytics page (`VirtualStage.Insights.platform_analytics/0`).

  The console lists recent activity ordered by `inserted_at` and filters users
  by `role`, while analytics counts date-bounded rows; none of those paths were
  covered by the original indexes (which were tuned for matching/booking).
  """

  def up do
    # `Admin.recent_bookings/1` / `Admin.bookings_for/2` (ORDER BY inserted_at DESC)
    execute "CREATE INDEX IF NOT EXISTS bookings_inserted_at_index ON bookings (inserted_at DESC)"

    execute "CREATE INDEX IF NOT EXISTS bookings_traveler_inserted_at_index ON bookings (traveler_id, inserted_at DESC)"

    # `Admin.recent_trips/1` / `Admin.trips_for_driver/2`
    execute "CREATE INDEX IF NOT EXISTS trips_inserted_at_index ON trips (inserted_at DESC)"

    execute "CREATE INDEX IF NOT EXISTS trips_driver_departure_index ON trips (driver_id, departure_time DESC)"

    # `Admin.riders/0`, `Admin.drivers/0` and analytics `new_7d`
    execute "CREATE INDEX IF NOT EXISTS users_role_inserted_at_index ON users (role, inserted_at DESC)"
    execute "CREATE INDEX IF NOT EXISTS users_inserted_at_index ON users (inserted_at DESC)"

    # Wallet ledger time-bounded revenue / top-up analytics
    execute "CREATE INDEX IF NOT EXISTS wallet_transactions_inserted_at_index ON wallet_transactions (inserted_at DESC)"
  end

  def down do
    execute "DROP INDEX IF EXISTS wallet_transactions_inserted_at_index"
    execute "DROP INDEX IF EXISTS users_inserted_at_index"
    execute "DROP INDEX IF EXISTS users_role_inserted_at_index"
    execute "DROP INDEX IF EXISTS trips_driver_departure_index"
    execute "DROP INDEX IF EXISTS trips_inserted_at_index"
    execute "DROP INDEX IF EXISTS bookings_traveler_inserted_at_index"
    execute "DROP INDEX IF EXISTS bookings_inserted_at_index"
  end
end
