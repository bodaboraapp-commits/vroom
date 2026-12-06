defmodule VirtualStage.ChatTest do
  use VirtualStage.DataCase, async: true

  alias VirtualStage.{Chat, Fixtures, Repo, Transit}
  alias VirtualStage.Chat.Message

  setup do
    Fixtures.settings!()
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!()
    traveler = Fixtures.user!(%{full_name: "Wanjiku Kamau", gender: :female})
    %{driver: driver, vehicle: vehicle, traveler: traveler}
  end

  defp accepted_booking(context) do
    trip = Fixtures.trip!(context.driver, context.vehicle)

    {:ok, {:pending_driver, booking}} =
      Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

    {:ok, accepted} = Transit.accept_booking(context.driver, booking.id)
    {:ok, _} = Transit.verify_meetup_pin(context.driver, accepted.id, accepted.meetup_pin)
    Repo.get!(Transit.Booking, accepted.id)
  end

  defp accepted_not_verified_booking(context) do
    trip = Fixtures.trip!(context.driver, context.vehicle)

    {:ok, {:pending_driver, booking}} =
      Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

    {:ok, accepted} = Transit.accept_booking(context.driver, booking.id)
    accepted
  end

  test "both participants can post and receive messages in real time", context do
    booking = accepted_booking(context)
    Transit.subscribe(booking.id)

    assert {:ok, %Message{} = message} =
             Chat.send_message(
               booking,
               context.traveler,
               "I am at the stage under the footbridge"
             )

    assert message.content == "I am at the stage under the footbridge"
    refute message.was_redacted_by_ai
    assert_receive {:new_message, %Message{} = received}
    assert received.id == message.id

    assert {:ok, _} = Chat.send_message(booking, context.driver, "I see you, silver Axio")
    assert Enum.count(Chat.list_messages(booking), &(&1.sender_id == context.traveler.id)) == 1
  end

  test "anti-bypass guard masks phone numbers until the PIN is verified", context do
    booking = accepted_not_verified_booking(context)

    assert {:ok, %Message{} = message} =
             Chat.send_message(
               booking,
               context.traveler,
               "just call me on 0712 345 678 or 254722000222"
             )

    refute message.content =~ "0712 345 678"
    assert message.content =~ "[number hidden until meetup]"
    assert message.was_redacted_by_ai

    # Once the physical meetup PIN is verified, plain chat is no longer masked.
    {:ok, verified_booking} =
      Transit.verify_meetup_pin(
        context.driver,
        booking.id,
        Repo.get!(Transit.Booking, booking.id).meetup_pin
      )

    assert {:ok, %Message{} = visible} =
             Chat.send_message(verified_booking, context.traveler, "my number is 0712 345 678")

    assert visible.content == "my number is 0712 345 678"
    refute visible.was_redacted_by_ai
  end

  test "chat is blocked until the booking is paid and matched", context do
    trip = Fixtures.trip!(context.driver, context.vehicle)

    {:ok, {:pending_driver, booking}} =
      Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

    assert {:error, :not_matched} =
             Chat.send_message(booking, context.traveler, "hello before match")
  end

  test "non participants cannot send messages", context do
    booking = accepted_not_verified_booking(context)
    stranger = Fixtures.user!()

    assert {:error, :not_authorized} = Chat.send_message(booking, stranger, "hello")
  end

  test "the meetup tip is posted to the thread on acceptance", context do
    booking = accepted_not_verified_booking(context)
    messages = Chat.list_messages(booking)

    assert Enum.any?(messages, &String.starts_with?(&1.content, "Suggested meetup point:"))
  end
end
