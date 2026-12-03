defmodule VirtualStage.Billing.MpesaCheckoutRequest do
  @moduledoc """
  Idempotency record for every Daraja STK Push. The `checkout_request_id` is
  unique so a retried M-Pesa webhook can be rejected inside a transaction.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "mpesa_checkout_requests" do
    belongs_to :user, VirtualStage.Accounts.User
    belongs_to :booking, VirtualStage.Transit.Booking
    field :purpose, Ecto.Enum, values: [:wallet_topup, :traveler_fee, :driver_fee]
    field :amount_kes, :decimal
    field :checkout_request_id, :string
    field :merchant_request_id, :string
    field :receipt, :string
    field :status, Ecto.Enum, values: [:pending, :success, :failed], default: :pending

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(request \\ %__MODULE__{}, attrs) do
    request
    |> cast(attrs, [
      :user_id,
      :booking_id,
      :purpose,
      :amount_kes,
      :checkout_request_id,
      :merchant_request_id,
      :receipt,
      :status
    ])
    |> validate_required([:user_id, :purpose, :amount_kes, :checkout_request_id])
    |> unique_constraint(:checkout_request_id)
  end
end
