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
        case Push.notify(user, payload) do
          :ok ->
            :ok

          {:error, :no_subscription} ->
            sms_fallback(user, payload)

          {:error, :expired_subscription} ->
            clear_subscription(user)
            sms_fallback(user, payload)

          {:error, reason} ->
            Logger.warning("[Push] delivery failed for #{user_id}: #{inspect(reason)}")
            {:error, reason}
        end
    end
  end

  defp sms_fallback(user, payload) do
    body = payload["body"] || payload[:body] || "You have a new Virtual Stage update."

    VirtualStage.Services.Sms.send_sms(user.phone_number, "Virtual Stage: #{body}")
    :ok
  end

  defp clear_subscription(user) do
    user
    |> Ecto.Changeset.change(push_subscription: nil)
    |> Repo.update()
  end
end
