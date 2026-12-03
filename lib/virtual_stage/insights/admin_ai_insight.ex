defmodule VirtualStage.Insights.AdminAiInsight do
  @moduledoc """
  A daily AI route-demand and supply-gap digest rendered in `/admin/insights`.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "admin_ai_insights" do
    field :insight_date, :date
    field :summary_markdown, :string
    field :top_corridors, {:array, :map}, default: []

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def changeset(insight \\ %__MODULE__{}, attrs) do
    insight
    |> cast(attrs, [:insight_date, :summary_markdown, :top_corridors])
    |> validate_required([:insight_date, :summary_markdown])
    |> unique_constraint(:insight_date)
  end
end
