defmodule VirtualStage.Billing.MpesaCheckoutRequest do
  @moduledoc """
  Idempotency/audit record for every Daraja STK Push.

  - `checkout_request_id` is unique so a retried M-Pesa webhook is applied once.
    It is `nil` for a *failed initiation* (Daraja returned an error instead of a
    checkout id).
  - `error_code` / `error_message` / `response_payload` capture the Daraja
    response for failures so the console can explain why a push was rejected.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "mpesa_checkout_requests" do
    belongs_to :user, VirtualStage.Accounts.User
    belongs_to :booking, VirtualStage.Transit.Booking
    belongs_to :trip, VirtualStage.Transit.Trip
    field :purpose, Ecto.Enum, values: [:wallet_topup, :traveler_fee, :driver_fee, :stage_fee]
    field :amount_kes, :decimal
    field :checkout_request_id, :string
    field :merchant_request_id, :string
    field :receipt, :string
    field :status, Ecto.Enum, values: [:pending, :success, :failed], default: :pending
    field :error_code, :string
    field :error_message, :string
    field :response_payload, :map
    field :initiated_at, :utc_datetime_usec

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(request \\ %__MODULE__{}, attrs) do
    request
    |> cast(attrs, [
      :user_id,
      :booking_id,
      :trip_id,
      :purpose,
      :amount_kes,
      :checkout_request_id,
      :merchant_request_id,
      :receipt,
      :status,
      :error_code,
      :error_message,
      :response_payload,
      :initiated_at
    ])
    |> validate_required([:user_id, :purpose, :amount_kes])
    |> unique_constraint(:checkout_request_id)
  end
end
