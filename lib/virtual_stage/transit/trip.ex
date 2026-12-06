defmodule VirtualStage.Transit.Trip do
  @moduledoc """
  A "Virtual Bus Stop": a scheduled one-way trip along a fixed corridor with
  selectable seat positions and a direct fuel-split price per seat.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @seat_positions ~w(front_left rear_right rear_middle rear_left)

  schema "trips" do
    belongs_to :driver, VirtualStage.Accounts.User
    belongs_to :vehicle, VirtualStage.Transit.Vehicle

    field :origin_name, :string
    field :origin_point, Geo.PostGIS.Geometry
    field :destination_name, :string
    field :destination_point, Geo.PostGIS.Geometry
    field :route_polyline, Geo.PostGIS.Geometry
    field :departure_time, :utc_datetime_usec
    field :fuel_share_price_kes, :decimal
    field :total_seats, :integer
    field :available_seats, :integer
    field :open_seat_positions, {:array, :string}, default: []
    field :women_only, :boolean, default: false
    field :current_lat, :float
    field :current_lng, :float

    field :stage_fee_paid_kes, :decimal, default: Decimal.new("0.00")
    field :stage_payment_source, :string
    field :stage_fee_checkout_id, :string

    field :status, Ecto.Enum,
      values: [
        :pending_activation,
        :open,
        :full,
        :in_progress,
        :closed,
        :completed,
        :cancelled,
        :expired
      ],
      default: :open

    has_many :bookings, VirtualStage.Transit.Booking

    timestamps(type: :utc_datetime_usec)
  end

  def seat_positions, do: @seat_positions

  def changeset(trip \\ %__MODULE__{}, attrs) do
    trip
    |> cast(attrs, [
      :driver_id,
      :vehicle_id,
      :origin_name,
      :origin_point,
      :destination_name,
      :destination_point,
      :route_polyline,
      :departure_time,
      :fuel_share_price_kes,
      :open_seat_positions,
      :women_only,
      :current_lat,
      :current_lng,
      :stage_fee_paid_kes,
      :stage_payment_source,
      :stage_fee_checkout_id,
      :status
    ])
    |> validate_required([
      :driver_id,
      :vehicle_id,
      :origin_name,
      :origin_point,
      :destination_name,
      :destination_point,
      :route_polyline,
      :departure_time,
      :fuel_share_price_kes,
      :open_seat_positions
    ])
    |> validate_length(:origin_name, min: 2, max: 120)
    |> validate_length(:destination_name, min: 2, max: 120)
    |> validate_number(:fuel_share_price_kes, greater_than_or_equal_to: 0, less_than: 100_000)
    |> validate_seat_positions()
    |> validate_departure_time()
    |> sync_seat_counts()
  end

  defp validate_seat_positions(changeset) do
    validate_change(changeset, :open_seat_positions, fn :open_seat_positions, positions ->
      cond do
        positions == [] ->
          [open_seat_positions: "pick at least one open seat"]

        Enum.any?(positions, &(&1 not in @seat_positions)) ->
          [open_seat_positions: "contains an unknown seat position"]

        length(Enum.uniq(positions)) != length(positions) ->
          [open_seat_positions: "contains duplicate seats"]

        true ->
          []
      end
    end)
  end

  defp validate_departure_time(changeset) do
    validate_change(changeset, :departure_time, fn :departure_time, departure_time ->
      if DateTime.compare(departure_time, DateTime.utc_now()) == :gt do
        []
      else
        [departure_time: "must be in the future"]
      end
    end)
  end

  defp sync_seat_counts(changeset) do
    case get_field(changeset, :open_seat_positions) do
      positions when is_list(positions) ->
        count = length(positions)
        changeset |> put_change(:total_seats, count) |> put_change(:available_seats, count)

      _ ->
        changeset
    end
  end
end
