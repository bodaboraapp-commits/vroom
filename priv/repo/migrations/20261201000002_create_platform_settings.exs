defmodule VirtualStage.Repo.Migrations.CreatePlatformSettings do
  use Ecto.Migration

  def up do
    execute("""
    CREATE TABLE platform_settings (
      id INT PRIMARY KEY DEFAULT 1 CHECK (id = 1),
      driver_stage_fee_kes NUMERIC(10,2) NOT NULL DEFAULT 50.00,
      traveler_stage_fee_kes NUMERIC(10,2) NOT NULL DEFAULT 30.00,
      launch_offer_active BOOLEAN NOT NULL DEFAULT TRUE,
      launch_free_traveler_swipes INT NOT NULL DEFAULT 3,
      launch_free_driver_matches INT NOT NULL DEFAULT 3,
      ai_features_enabled BOOLEAN NOT NULL DEFAULT TRUE,
      inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )
    """)

    execute("INSERT INTO platform_settings (id) VALUES (1) ON CONFLICT DO NOTHING")
  end

  def down do
    execute "DROP TABLE platform_settings"
  end
end
