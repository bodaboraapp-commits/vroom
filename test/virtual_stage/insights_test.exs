defmodule VirtualStage.InsightsTest do
  use VirtualStage.DataCase, async: true

  alias VirtualStage.{Fixtures, Insights, Repo, Transit}
  alias VirtualStage.Insights.AdminAiInsight
  alias VirtualStage.Transit.Booking

  setup do
    Fixtures.settings!()
    %{driver: driver, vehicle: vehicle} = Fixtures.driver!()
    traveler = Fixtures.user!(%{full_name: "Wanjiku Kamau", gender: :female})
    %{driver: driver, vehicle: vehicle, traveler: traveler}
  end

  test "corridor stats compare unmatched demand with open trip supply", context do
    Fixtures.trip!(context.driver, context.vehicle, %{
      origin_name: "Juja Stage",
      destination_name: "Afya Centre CBD"
    })

    tomorrow = Date.add(Date.utc_today(), 1)

    {:ok, _} =
      Transit.create_route_alert(context.traveler, %{
        origin_name: "Juja Stage",
        origin_point: Fixtures.stage_point("Juja Stage"),
        destination_name: "Afya Centre CBD",
        destination_point: Fixtures.stage_point("Afya Centre CBD"),
        desired_time: DateTime.new!(tomorrow, ~T[04:00:00], "Etc/UTC")
      })

    stats = Insights.corridor_stats()
    juja = Enum.find(stats, &(&1.origin == "Juja Stage"))

    assert juja.demand == 1
    assert juja.supply == 1
  end

  test "generate_daily_digest persists one insight row per day" do
    assert {:ok, %AdminAiInsight{} = insight} = Insights.generate_daily_digest(~D[2026-12-03])
    assert insight.summary_markdown =~ "Route demand"
    assert Insights.latest_daily_digest()

    assert {:ok, _} = Insights.generate_daily_digest(~D[2026-12-03])
    assert Repo.aggregate(AdminAiInsight, :count) == 1
  end

  test "flagged bookings surface PIN locked rides with a dossier", context do
    trip = Fixtures.trip!(context.driver, context.vehicle)

    {:ok, {:pending_driver, booking}} =
      Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

    {:ok, accepted} = Transit.accept_booking(context.driver, booking.id)

    for _ <- 1..5 do
      Transit.verify_meetup_pin(context.driver, accepted.id, "0000")
    end

    assert [%Booking{id: id} | _] = Insights.flagged_bookings()
    assert id == accepted.id
  end

  test "platform stats aggregate revenue from paid stage fees", context do
    trip = Fixtures.trip!(context.driver, context.vehicle)

    {:ok, {:pending_driver, booking}} =
      Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

    {:ok, _} = Transit.accept_booking(context.driver, booking.id)

    stats = Insights.platform_stats()
    assert stats.bookings >= 1
    assert stats.active_rides >= 1
    assert Decimal.gt?(Decimal.new(stats.revenue_kes), Decimal.new("0"))
    assert stats.users >= 2
    _ = booking
  end
end
