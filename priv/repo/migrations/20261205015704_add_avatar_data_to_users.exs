defmodule VirtualStage.Repo.Migrations.AddAvatarDataToUsers do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :avatar_data, :binary
      add :avatar_content_type, :string
    end
  end
end
