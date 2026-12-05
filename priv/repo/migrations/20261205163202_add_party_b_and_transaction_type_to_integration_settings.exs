defmodule VirtualStage.Repo.Migrations.AddPartyBAndTransactionTypeToIntegrationSettings do
  use Ecto.Migration

  def change do
    alter table(:integration_settings) do
      add :sandbox_party_b, :string
      add :production_party_b, :string
      add :sandbox_transaction_type, :string
      add :production_transaction_type, :string
    end
  end
end
