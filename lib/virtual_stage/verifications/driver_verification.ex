defmodule VirtualStage.Verifications.DriverVerification do
  @moduledoc "A driver identity, vehicle and liveness submission for AI/admin review."

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @statuses [:pending, :approved, :rejected]

  schema "driver_verifications" do
    belongs_to :user, VirtualStage.Accounts.User
    belongs_to :reviewer, VirtualStage.Accounts.User

    field :status, Ecto.Enum, values: @statuses, default: :pending
    field :id_front, :binary
    field :id_front_type, :string
    field :id_back, :binary
    field :id_back_type, :string
    field :selfie, :binary
    field :selfie_type, :string
    field :car_plate, :binary
    field :car_plate_type, :string
    field :liveness, :map, default: %{}
    field :ai_review, :map, default: %{}
    field :ai_confidence, :float
    field :notes, :string
    field :submitted_at, :utc_datetime_usec
    field :reviewed_at, :utc_datetime_usec

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(verification, attrs) do
    verification
    |> cast(attrs, [
      :user_id,
      :reviewer_id,
      :status,
      :id_front,
      :id_front_type,
      :id_back,
      :id_back_type,
      :selfie,
      :selfie_type,
      :car_plate,
      :car_plate_type,
      :liveness,
      :ai_review,
      :ai_confidence,
      :notes,
      :submitted_at,
      :reviewed_at
    ])
    |> validate_required([:user_id, :status])
    |> validate_inclusion(:status, @statuses)
  end
end
