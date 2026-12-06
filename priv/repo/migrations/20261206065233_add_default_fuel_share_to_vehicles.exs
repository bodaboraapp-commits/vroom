defmodule VirtualStage.Repo.Migrations.AddDefaultFuelShareToVehicles do
  use Ecto.Migration

  def change do
    alter table(:vehicles) do
      add :default_fuel_share_kes, :decimal,
        precision: 10,
        scale: 2,
        null: false,
        default: 150.00
    end
  end
end
