defmodule VirtualStage.Transit.Review do
  @moduledoc """
  A post-trip rating left by either party. Reviews feed `rating_avg` and the AI
  one line `ai_review_summary`.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "reviews" do
    belongs_to :booking, VirtualStage.Transit.Booking
    belongs_to :reviewer, VirtualStage.Accounts.User
    belongs_to :reviewee, VirtualStage.Accounts.User
    field :rating, :integer
    field :comment, :string

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def changeset(review \\ %__MODULE__{}, attrs) do
    review
    |> cast(attrs, [:booking_id, :reviewer_id, :reviewee_id, :rating, :comment])
    |> validate_required([:booking_id, :reviewer_id, :reviewee_id, :rating])
    |> validate_number(:rating, greater_than_or_equal_to: 1, less_than_or_equal_to: 5)
    |> validate_length(:comment, max: 500)
    |> unique_constraint([:booking_id, :reviewer_id])
  end
end
