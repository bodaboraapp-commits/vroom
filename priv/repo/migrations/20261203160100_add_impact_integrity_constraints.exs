defmodule VirtualStage.Repo.Migrations.AddImpactIntegrityConstraints do
  use Ecto.Migration

  @moduledoc """
  Database-level guard rails for the carbon & impact engine (PROJECT_SPEC-v2
  Section 11), layered under the `Billing.change_settings/2` changeset
  validation and the `Transit.complete_booking/2` transaction so no other code
  path (seeds, scripts, future admin actions, raw SQL) can persist physically
  impossible values.

  * `platform_settings.co2_factor_kg_per_km` must stay in `(0, 1.0]` kg/km.
  * Impact counters can never go negative.
  * Per-ride receipt values (nullable until a booking completes) are
    non-negative when present.
  """

  def change do
    create constraint(
             :platform_settings,
             :co2_factor_kg_per_km_range,
             check: "co2_factor_kg_per_km > 0 AND co2_factor_kg_per_km <= 1.0"
           )

    create constraint(
             :users,
             :impact_counters_non_negative,
             check: "total_co2_saved_kg >= 0 AND total_shared_rides >= 0"
           )

    create constraint(
             :bookings,
             :impact_receipt_non_negative,
             check: "COALESCE(segment_distance_km, 0) >= 0 AND COALESCE(co2_saved_kg, 0) >= 0"
           )
  end
end
