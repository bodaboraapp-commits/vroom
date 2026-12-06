defmodule VirtualStage.Transit.Vehicle do
  @moduledoc """
  A driver's car. The licensed plate is unique across the platform because it is
  the physical identity travelers verify at the stage.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "vehicles" do
    belongs_to :driver, VirtualStage.Accounts.User
    field :make_model, :string
    field :color, :string
    field :license_plate, :string
    field :car_photo_url, :string
    field :car_photo_data, :binary
    field :car_photo_content_type, :string
    field :ai_verified_plate, :boolean, default: false
    field :max_seats, :integer, default: 4
    field :default_fuel_share_kes, :decimal, default: Decimal.new("150.00")

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(vehicle \\ %__MODULE__{}, attrs) do
    vehicle
    |> cast(attrs, [
      :driver_id,
      :make_model,
      :color,
      :license_plate,
      :car_photo_url,
      :ai_verified_plate,
      :max_seats,
      :default_fuel_share_kes
    ])
    |> validate_required([
      :driver_id,
      :make_model,
      :color,
      :license_plate,
      :car_photo_url,
      :max_seats
    ])
    |> validate_length(:make_model, min: 2, max: 60)
    |> validate_length(:color, min: 2, max: 30)
    |> update_change(:license_plate, &String.upcase(String.trim(&1)))
    |> validate_format(:license_plate, ~r/^[A-Z]{2,3}\s?\d{3}[A-Z]$/)
    |> validate_number(:max_seats, greater_than_or_equal_to: 1, less_than_or_equal_to: 7)
    |> validate_number(:default_fuel_share_kes, greater_than_or_equal_to: 0)
    |> unique_constraint(:license_plate)
  end
end
