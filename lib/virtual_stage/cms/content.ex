defmodule VirtualStage.Cms.Content do
  @moduledoc """
  One editable piece of public site copy managed from the admin CMS.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "cms_contents" do
    field :key, :string
    field :label, :string
    field :section, :string, default: "Landing"
    field :kind, :string, default: "text"
    field :value, :string, default: ""

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(content \\ %__MODULE__{}, attrs) do
    content
    |> cast(attrs, [:key, :label, :section, :kind, :value])
    |> validate_required([:key, :label, :section, :kind, :value])
    |> validate_length(:key, max: 80)
    |> validate_length(:value, max: 5000)
    |> unique_constraint(:key)
  end
end
