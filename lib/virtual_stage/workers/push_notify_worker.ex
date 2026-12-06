defmodule VirtualStage.Workers.PushNotifyWorker do
  @moduledoc """
  Delivers a Web Push VAPID notification, falling back to an Africa's Talking SMS
  when the user has no active push subscription (or the endpoint expired).
  """

  use Oban.Worker, queue: :notifications, max_attempts: 5

  require Logger

  alias VirtualStage.{Accounts, Repo}
  alias VirtualStage.Services.Push

  @impl true
  def perform(%Oban.Job{args: %{"user_id" => user_id} = args}) do
    payload = Map.get(args, "payload", %{})

    case Accounts.get_user(user_id) do
      nil ->
        :ok

      user ->
        preferences = Accounts.notification_preferences(user)

        cond do
          preferences["push"] ->
            case Push.notify(user, payload) do
              :ok ->
                :ok

              {:error, :no_subscription} ->
                sms_fallback(user, payload, preferences)

              {:error, :expired_subscription} ->
                clear_subscription(user)
                sms_fallback(user, payload, preferences)

              {:error, reason} ->
                Logger.warning("[Push] delivery failed for #{user_id}: #{inspect(reason)}")
                {:error, reason}
            end

          preferences["sms"] ->
            sms_fallback(user, payload, preferences)

          true ->
            :ok
        end
    end
  end

  defp sms_fallback(user, payload, preferences) do
    if preferences["sms"] do
      body = payload["body"] || payload[:body] || "You have a new Vroom update."

      VirtualStage.Services.Sms.send_sms(user.phone_number, "Vroom: #{body}")
      :ok
    else
      :ok
    end
  end

  defp clear_subscription(user) do
    user
    |> Ecto.Changeset.change(push_subscription: nil)
    |> Repo.update()
  end
end
