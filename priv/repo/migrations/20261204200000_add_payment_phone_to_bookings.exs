defmodule VirtualStage.Repo.Migrations.AddPaymentPhoneToBookings do
  use Ecto.Migration

  def up do
    alter table(:bookings) do
      add :payment_phone, :string
    end
  end

  def down do
    alter table(:bookings) do
      remove :payment_phone
    end
  end
end
