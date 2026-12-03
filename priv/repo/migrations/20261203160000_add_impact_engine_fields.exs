defmodule VirtualStage.Repo.Migrations.AddImpactEngineFields do
  use Ecto.Migration

  @moduledoc """
  Carbon & Impact engine (PROJECT_SPEC-v2 Section 11).

  Adds the lifetime sustainability ledgers, the immutable per-ride impact
  receipt and the admin-tunable emission baseline. Additive only: existing
  rows inherit the safe defaults.
  """

  def up do
    alter table(:users) do
      add :total_co2_saved_kg, :decimal, precision: 10, scale: 2, null: false, default: 0.00
      add :total_shared_rides, :integer, null: false, default: 0
    end

    alter table(:bookings) do
      add :segment_distance_km, :decimal, precision: 10, scale: 2, default: 0.00
      add :co2_saved_kg, :decimal, precision: 10, scale: 2, default: 0.00
    end

    alter table(:platform_settings) do
      add :co2_factor_kg_per_km, :decimal, precision: 6, scale: 4, null: false, default: 0.18
    end
  end

  def down do
    alter table(:platform_settings) do
      remove :co2_factor_kg_per_km
    end

    alter table(:bookings) do
      remove :co2_saved_kg
      remove :segment_distance_km
    end

    alter table(:users) do
      remove :total_shared_rides
      remove :total_co2_saved_kg
    end
  end
end
