defmodule VirtualStage.Repo.Migrations.AddVehiclePhotoData do
  use Ecto.Migration

  def change do
    alter table(:vehicles) do
      add :car_photo_data, :binary
      add :car_photo_content_type, :string
    end
  end
end
