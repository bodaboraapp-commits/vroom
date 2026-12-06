defmodule VirtualStage.Transit.RouteAlert do
  @moduledoc """
  An unmatched traveler search ("Notify Me"). Route alerts are the demand signal
  behind the admin AI supply-gap digest.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "route_alerts" do
    belongs_to :traveler, VirtualStage.Accounts.User
    field :origin_name, :string
    field :origin_point, Geo.PostGIS.Geometry
    field :destination_name, :string
    field :destination_point, Geo.PostGIS.Geometry
    field :desired_time, :utc_datetime_usec
    field :fulfilled, :boolean, default: false

    field :status, Ecto.Enum,
      values: [:active, :paused, :fulfilled, :cancelled],
      default: :active

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def changeset(alert \\ %__MODULE__{}, attrs) do
    alert
    |> cast(attrs, [
      :traveler_id,
      :origin_name,
      :origin_point,
      :destination_name,
      :destination_point,
      :desired_time,
      :fulfilled,
      :status
    ])
    |> validate_required([
      :traveler_id,
      :origin_name,
      :origin_point,
      :destination_name,
      :destination_point,
      :desired_time
    ])
  end
end
