defmodule VirtualStage.Notifications.Notification do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "notifications" do
    belongs_to :user, VirtualStage.Accounts.User
    field :kind, :string
    field :title, :string
    field :body, :string
    field :url, :string
    field :read_at, :utc_datetime_usec

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def changeset(notification \\ %__MODULE__{}, attrs) do
    notification
    |> cast(attrs, [:user_id, :kind, :title, :body, :url, :read_at])
    |> validate_required([:user_id, :kind, :title])
  end
end
