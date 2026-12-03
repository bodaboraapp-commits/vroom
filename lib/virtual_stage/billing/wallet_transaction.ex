defmodule VirtualStage.Billing.WalletTransaction do
  @moduledoc """
  Append-only wallet ledger. Every balance mutation writes one row so the
  wallet screen and dispute handling have a full audit trail.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "wallet_transactions" do
    belongs_to :user, VirtualStage.Accounts.User
    belongs_to :booking, VirtualStage.Transit.Booking
    field :amount_kes, :decimal
    field :type, Ecto.Enum, values: [:topup, :stage_fee_debit, :decline_refund_credit]
    field :description, :string

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def changeset(transaction \\ %__MODULE__{}, attrs) do
    transaction
    |> cast(attrs, [:user_id, :booking_id, :amount_kes, :type, :description])
    |> validate_required([:user_id, :amount_kes, :type])
  end
end
