defmodule VirtualStage.Repo.Migrations.AddContactMessagesIndexes do
  use Ecto.Migration

  @moduledoc """
  Read index for the contact-form inbox. B's `VirtualStage.Contact.list_messages/0`
  lists submissions newest-first (`ORDER BY inserted_at DESC`); the table only
  had its primary key, so add the covering index for that ordering.
  """

  def change do
    create index(:contact_messages, [:inserted_at], name: :contact_messages_inserted_at_index)
  end
end
