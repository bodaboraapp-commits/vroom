defmodule VirtualStage.Repo.Migrations.AddProviderVendorsToIntegrationSettings do
  use Ecto.Migration

  def up do
    alter table(:integration_settings) do
      add :sandbox_vendor, :string
      add :production_vendor, :string
    end
  end

  def down do
    alter table(:integration_settings) do
      remove :sandbox_vendor
      remove :production_vendor
    end
  end
end
