defmodule VirtualStage.Transit.Booking do
  @moduledoc """
  A seat reservation plus the 4 digit physical handshake PIN.

  Security invariant: `meetup_pin` is only ever rendered to the traveler, and
  `driver.pochi_phone_number` is only loaded into the traveler's socket after
  `pin_verified_at` is set.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @statuses [
    :swiped_left,
    :pending_payment,
    :pending_driver,
    :accepted,
    :in_transit,
    :declined,
    :completed,
    :cancelled
  ]

  schema "bookings" do
    belongs_to :trip, VirtualStage.Transit.Trip
    belongs_to :traveler, VirtualStage.Accounts.User

    field :seats_booked, :integer, default: 1
    field :selected_seats, {:array, :string}, default: []
    field :pickup_point, Geo.PostGIS.Geometry
    field :dropoff_point, Geo.PostGIS.Geometry
    field :traveler_fee_paid_kes, :decimal
    field :driver_fee_paid_kes, :decimal, default: Decimal.new("0.00")
    field :payment_source, Ecto.Enum, values: [:free_credit, :wallet, :mpesa_stk]
    field :mpesa_checkout_request_id, :string
    field :payment_phone, :string
    field :meetup_pin, :string
    field :pin_attempts, :integer, default: 0
    field :pin_verified_at, :utc_datetime_usec
    field :meetup_verified_point, Geo.PostGIS.Geometry
    field :status, Ecto.Enum, values: @statuses, default: :pending_payment
    field :live_share_token, :binary_id
    field :expiry_job_id, :integer
    field :ai_dispute_dossier, :map
    field :segment_distance_km, :decimal, default: Decimal.new("0.00")
    field :co2_saved_kg, :decimal, default: Decimal.new("0.00")
    field :accepted_at, :utc_datetime_usec
    field :completed_at, :utc_datetime_usec
    field :cancelled_by, :string
    field :cancelled_at, :utc_datetime_usec

    timestamps(type: :utc_datetime_usec)
  end

  def statuses, do: @statuses

  @doc "Matching succeeds when the driver accepts the request (accepted_at is set)."
  def matching_successful?(%__MODULE__{accepted_at: accepted_at}), do: not is_nil(accepted_at)

  @doc "Matching is complete only after the handshake PIN is verified."
  def matching_complete?(%__MODULE__{pin_verified_at: pin_verified_at}),
    do: not is_nil(pin_verified_at)

  @doc "Accept transition: records the match timestamp used by time-to-match KPIs."
  def accept_changeset(booking, attrs) do
    booking
    |> changeset(attrs)
    |> put_change(:accepted_at, DateTime.utc_now())
  end

  @doc "Completion transition: records the lifecycle timestamp used by windowed KPIs."
  def complete_changeset(booking, attrs) do
    booking
    |> changeset(attrs)
    |> put_change(:completed_at, DateTime.utc_now())
  end

  def changeset(booking \\ %__MODULE__{}, attrs) do
    booking
    |> cast(attrs, [
      :trip_id,
      :traveler_id,
      :seats_booked,
      :selected_seats,
      :pickup_point,
      :dropoff_point,
      :traveler_fee_paid_kes,
      :driver_fee_paid_kes,
      :payment_source,
      :mpesa_checkout_request_id,
      :payment_phone,
      :meetup_pin,
      :pin_attempts,
      :pin_verified_at,
      :meetup_verified_point,
      :status,
      :expiry_job_id,
      :live_share_token,
      :ai_dispute_dossier,
      :segment_distance_km,
      :co2_saved_kg,
      :cancelled_by,
      :cancelled_at
    ])
    |> validate_required([:trip_id, :traveler_id, :seats_booked, :pickup_point, :dropoff_point])
    |> validate_number(:seats_booked, greater_than: 0, less_than_or_equal_to: 4)
    |> validate_number(:pin_attempts, greater_than_or_equal_to: 0)
    |> unique_constraint([:trip_id, :traveler_id])
  end
end
