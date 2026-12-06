defmodule VirtualStage.Repo.Migrations.AddSavedMpesaPhoneToUsers do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :saved_mpesa_phone, :string
    end
  end
end
