defmodule VirtualStage.Accounts.PhoneOtp do
  @moduledoc """
  A one-time login code. Only a bcrypt hash of the 6 digit code is stored, with a
  5 minute TTL and a maximum of 5 verification attempts.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "phone_otps" do
    field :phone_number, :string
    field :otp_hash, :string
    field :expires_at, :utc_datetime_usec
    field :attempts, :integer, default: 0

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def changeset(otp \\ %__MODULE__{}, attrs) do
    otp
    |> cast(attrs, [:phone_number, :otp_hash, :expires_at, :attempts])
    |> validate_required([:phone_number, :otp_hash, :expires_at])
    |> validate_format(:phone_number, ~r/^\+254\d{9}$/)
    |> validate_number(:attempts, greater_than_or_equal_to: 0)
  end
end
