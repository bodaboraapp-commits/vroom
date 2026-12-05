defmodule VirtualStage.Contact do
  @moduledoc """
  Stores messages from the public contact form so the team can follow up.
  """

  import Ecto.Query, warn: false

  alias VirtualStage.Contact.Message
  alias VirtualStage.Repo

  def create_message(attrs) do
    %Message{}
    |> Message.changeset(attrs)
    |> Repo.insert()
  end

  def list_messages do
    Repo.all(from message in Message, order_by: [desc: message.inserted_at])
  end
end
