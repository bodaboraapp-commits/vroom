defmodule VirtualStage.Contact.Message do
  @moduledoc "A message submitted through the public contact form."
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "contact_messages" do
    field :name, :string
    field :contact, :string
    field :message, :string
    field :status, :string, default: "new"

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(message \\ %__MODULE__{}, attrs) do
    message
    |> cast(attrs, [:name, :contact, :message])
    |> validate_required([:name, :contact, :message])
    |> validate_length(:name, min: 2, max: 80)
    |> validate_length(:contact, min: 5, max: 120)
    |> validate_length(:message, min: 10, max: 2000)
  end
end
