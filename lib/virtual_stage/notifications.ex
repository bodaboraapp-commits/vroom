defmodule VirtualStage.Notifications do
  @moduledoc """
  Lightweight in-app notification inbox. Notifications are separate from Web
  Push/SMS: every important match, PIN, stage and trip event is persisted so a
  commuter can recover the story even when a push was missed.
  """

  import Ecto.Query

  alias VirtualStage.Repo
  alias VirtualStage.Notifications.Notification

  @pubsub VirtualStage.PubSub

  @doc "Stores a notification and broadcasts it to the user's inbox."
  def create(user_id, attrs) do
    attrs = Map.new(attrs)

    %Notification{}
    |> Notification.changeset(Map.put(attrs, :user_id, user_id))
    |> Repo.insert()
    |> case do
      {:ok, notification} ->
        Phoenix.PubSub.broadcast(@pubsub, topic(user_id), {:notification_created, notification})
        {:ok, notification}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def list_for_user(user_id, limit \\ 60) do
    Repo.all(
      from n in Notification,
        where: n.user_id == ^user_id,
        order_by: [desc: n.inserted_at],
        limit: ^limit
    )
  end

  def unread_count(user_id) do
    Repo.aggregate(
      from(n in Notification, where: n.user_id == ^user_id and is_nil(n.read_at)),
      :count
    )
  end

  def mark_read(user_id, notification_id) do
    case Repo.get_by(Notification, id: notification_id, user_id: user_id) do
      nil ->
        {:error, :not_found}

      notification ->
        notification
        |> Ecto.Changeset.change(read_at: notification.read_at || DateTime.utc_now())
        |> Repo.update()
    end
  end

  def mark_all_read(user_id) do
    now = DateTime.utc_now()

    {count, _} =
      Repo.update_all(
        from(n in Notification, where: n.user_id == ^user_id and is_nil(n.read_at)),
        set: [read_at: now]
      )

    Phoenix.PubSub.broadcast(@pubsub, topic(user_id), :notifications_read)
    {:ok, count}
  end

  def subscribe(user_id), do: Phoenix.PubSub.subscribe(@pubsub, topic(user_id))

  defp topic(user_id), do: "notifications:#{user_id}"
end
