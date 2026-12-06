defmodule VirtualStage.Chat do
  @moduledoc """
  Real-time booking chat guarded by the AI anti-bypass check.

  While a booking is `accepted` (before the physical meetup PIN is verified) any
  phone or Lipa na Pochi number is masked, so the platform fee cannot be
  bypassed by arranging payment in chat.
  """

  import Ecto.Query, warn: false

  alias VirtualStage.Repo
  alias VirtualStage.Accounts.User
  alias VirtualStage.Chat.Message
  alias VirtualStage.Transit

  def list_messages(%VirtualStage.Transit.Booking{id: booking_id}) do
    Repo.all(
      from m in Message,
        where: m.booking_id == ^booking_id,
        order_by: [asc: m.inserted_at],
        preload: [:sender]
    )
  end

  @doc """
  Sends a message from a participant. The anti-bypass guard runs synchronously
  while the booking is accepted but not yet PIN verified.
  """
  def send_message(%VirtualStage.Transit.Booking{} = booking, %User{} = sender, content) do
    cond do
      not Transit.participant?(booking, sender) ->
        {:error, :not_authorized}

      booking.status not in [:accepted, :in_transit, :completed] ->
        {:error, :not_matched}

      true ->
        {content, redacted?} = guard(booking, content)

        %Message{}
        |> Message.changeset(%{
          booking_id: booking.id,
          sender_id: sender.id,
          content: content,
          was_redacted_by_ai: redacted?
        })
        |> Repo.insert()
        |> case do
          {:ok, message} ->
            message = Repo.preload(message, [:sender])

            Phoenix.PubSub.broadcast(
              VirtualStage.PubSub,
              "booking:#{booking.id}",
              {:new_message, message}
            )

            {:ok, message}

          error ->
            error
        end
    end
  end

  @doc """
  Adds a platform message (e.g. the AI meetup landmark tip). Stored with the
  driver as the sender so the message thread schema stays referentially intact,
  and clearly labelled as a Vroom tip in the UI.
  """
  def post_meetup_tip(%VirtualStage.Transit.Booking{} = booking, trip) do
    booking = Repo.preload(booking, [:traveler], force: true)

    landmarks =
      case VirtualStage.RouteCatalog.safe_landmarks(trip.origin_name, trip.destination_name) do
        [] -> ["the lit stage shelter"]
        list -> list
      end

    tip =
      "Suggested meetup point: #{Enum.at(landmarks, 0)}. " <>
        "Walk with #{booking.traveler.full_name} to the car #{trip.origin_name} side and confirm the plate before the handshake PIN."

    %Message{}
    |> Message.changeset(%{
      booking_id: booking.id,
      sender_id: trip.driver_id,
      content: tip,
      was_redacted_by_ai: true
    })
    |> Repo.insert()
    |> case do
      {:ok, message} ->
        Phoenix.PubSub.broadcast(
          VirtualStage.PubSub,
          "booking:#{booking.id}",
          {:new_message, Repo.preload(message, [:sender])}
        )

        {:ok, message}

      error ->
        error
    end
  end

  @doc """
  Runs the anti-bypass screening. Regex detection always runs; the LLM is only
  consulted for messages that do not match the obvious patterns.
  """
  def guard(%VirtualStage.Transit.Booking{status: :accepted}, content) do
    result = VirtualStage.Services.AI.screen_chat_message(content)

    case result do
      {:ok, %{} = map} ->
        sanitized = map["sanitized_content"] || map[:sanitized_content] || content
        contains = map["contains_contact_info"] || map[:contains_contact_info] || false
        {sanitized, contains}

      %{} = map ->
        sanitized = map["sanitized_content"] || map[:sanitized_content] || content
        contains = map["contains_contact_info"] || map[:contains_contact_info] || false
        {sanitized, contains}

      _ ->
        {content, false}
    end
  end

  def guard(_booking, content), do: {content, false}
end
