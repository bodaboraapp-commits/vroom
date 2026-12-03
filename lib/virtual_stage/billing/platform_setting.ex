defmodule VirtualStage.Billing.PlatformSetting do
  @moduledoc """
  Singleton configuration row (id = 1) controlled from `/admin`.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :integer, autogenerate: false}

  schema "platform_settings" do
    field :driver_stage_fee_kes, :decimal, default: Decimal.new("50.00")
    field :traveler_stage_fee_kes, :decimal, default: Decimal.new("30.00")
    field :launch_offer_active, :boolean, default: true
    field :launch_free_traveler_swipes, :integer, default: 3
    field :launch_free_driver_matches, :integer, default: 3
    field :ai_features_enabled, :boolean, default: true
    field :co2_factor_kg_per_km, :decimal, default: Decimal.new("0.1800")

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(settings, attrs) do
    settings
    |> cast(attrs, [
      :driver_stage_fee_kes,
      :traveler_stage_fee_kes,
      :launch_offer_active,
      :launch_free_traveler_swipes,
      :launch_free_driver_matches,
      :ai_features_enabled,
      :co2_factor_kg_per_km
    ])
    |> validate_required([
      :driver_stage_fee_kes,
      :traveler_stage_fee_kes,
      :launch_free_traveler_swipes,
      :launch_free_driver_matches
    ])
    |> validate_number(:driver_stage_fee_kes, greater_than_or_equal_to: 0)
    |> validate_number(:traveler_stage_fee_kes, greater_than_or_equal_to: 0)
    |> validate_number(:launch_free_traveler_swipes,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 100
    )
    |> validate_number(:launch_free_driver_matches,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 100
    )
    |> validate_number(:co2_factor_kg_per_km,
      greater_than: 0,
      less_than_or_equal_to: 1.0
    )
  end
end
