defmodule VirtualStage.Repo.Migrations.AddPaymentFieldsToIntegrationSettings do
  use Ecto.Migration

  def up do
    alter table(:integration_settings) do
      add :sandbox_secret_encrypted, :text
      add :production_secret_encrypted, :text
      add :sandbox_passkey_encrypted, :text
      add :production_passkey_encrypted, :text
      add :sandbox_shortcode, :string
      add :production_shortcode, :string
      add :sandbox_callback_url, :string
      add :production_callback_url, :string
    end
  end

  def down do
    alter table(:integration_settings) do
      remove :sandbox_secret_encrypted
      remove :production_secret_encrypted
      remove :sandbox_passkey_encrypted
      remove :production_passkey_encrypted
      remove :sandbox_shortcode
      remove :production_shortcode
      remove :sandbox_callback_url
      remove :production_callback_url
    end
  end
end
