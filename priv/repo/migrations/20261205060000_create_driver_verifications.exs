defmodule VirtualStage.Repo.Migrations.CreateDriverVerifications do
  use Ecto.Migration

  def change do
    create table(:driver_verifications, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :reviewer_id, references(:users, type: :binary_id, on_delete: :nilify_all)
      add :status, :string, null: false, default: "pending"
      add :id_front, :binary
      add :id_front_type, :string
      add :id_back, :binary
      add :id_back_type, :string
      add :selfie, :binary
      add :selfie_type, :string
      add :car_plate, :binary
      add :car_plate_type, :string
      add :liveness, :map, default: %{}
      add :ai_review, :map, default: %{}
      add :ai_confidence, :float
      add :notes, :text
      add :submitted_at, :utc_datetime_usec
      add :reviewed_at, :utc_datetime_usec

      timestamps(type: :utc_datetime_usec)
    end

    create index(:driver_verifications, [:user_id])
    create index(:driver_verifications, [:status])
  end
end
