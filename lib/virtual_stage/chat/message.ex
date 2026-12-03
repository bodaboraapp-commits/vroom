defmodule VirtualStage.Chat.Message do
  @moduledoc """
  Ride chat message, scoped to a confirmed booking.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "messages" do
    belongs_to :booking, VirtualStage.Transit.Booking
    belongs_to :sender, VirtualStage.Accounts.User, foreign_key: :sender_id
    field :content, :string
    field :was_redacted_by_ai, :boolean, default: false

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def changeset(message \\ %__MODULE__{}, attrs) do
    message
    |> cast(attrs, [:booking_id, :sender_id, :content, :was_redacted_by_ai])
    |> validate_required([:booking_id, :sender_id, :content])
    |> validate_length(:content, min: 1, max: 1_000)
    |> update_change(:content, &String.trim/1)
  end
end
