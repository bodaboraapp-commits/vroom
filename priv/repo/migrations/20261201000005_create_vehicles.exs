defmodule VirtualStage.Repo.Migrations.CreateVehicles do
  use Ecto.Migration

  def up do
    execute("""
    CREATE TABLE vehicles (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      driver_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      make_model TEXT NOT NULL,
      color TEXT NOT NULL,
      license_plate TEXT UNIQUE NOT NULL,
      car_photo_url TEXT NOT NULL,
      ai_verified_plate BOOLEAN NOT NULL DEFAULT FALSE,
      max_seats INT NOT NULL CHECK (max_seats BETWEEN 1 AND 7),
      inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )
    """)

    execute "CREATE INDEX vehicles_driver_id_index ON vehicles (driver_id)"
  end

  def down do
    execute "DROP TABLE vehicles"
  end
end
