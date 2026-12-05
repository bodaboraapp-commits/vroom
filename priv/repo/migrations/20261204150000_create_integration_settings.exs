defmodule VirtualStage.Repo.Migrations.CreateIntegrationSettings do
  use Ecto.Migration

  def up do
    create table(:integration_settings, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :provider, :string, null: false
      add :active_environment, :string, null: false, default: "sandbox"
      add :sandbox_key_encrypted, :text
      add :production_key_encrypted, :text
      add :sandbox_base_url, :string
      add :production_base_url, :string
      add :sandbox_model, :string
      add :production_model, :string
      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:integration_settings, [:provider])
  end

  def down do
    drop table(:integration_settings)
  end
end
