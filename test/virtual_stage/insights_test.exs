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

  test "kpi_dashboard exposes hero + secondary metrics for a window" do
    kpis = Insights.kpi_dashboard(:"30d")

    assert kpis.range == :"30d"
    assert kpis.range_label == "Last 30 days"
    assert kpis.comparison_label == "vs previous 30 days"
    assert length(kpis.hero) == 6
    assert length(kpis.secondary) == 6
    assert Enum.all?(kpis.hero, &(&1.previous != nil))

    assert Enum.map(kpis.hero, & &1.key) == [
             :completed_rides,
             :stage_fee_revenue,
             :match_completion_rate,
             :seat_fill_rate,
             :repeat_rider_rate,
             :co2_saved_kg
           ]

    trended = Enum.filter(kpis.hero, &Map.has_key?(&1, :trend))

    assert Enum.map(trended, & &1.key) == [
             :completed_rides,
             :stage_fee_revenue,
             :seat_fill_rate,
             :co2_saved_kg
           ]

    assert Enum.all?(trended, fn metric -> length(metric.trend) >= 7 end)

    assert Enum.all?(trended, fn metric ->
             length(metric.trend_labels) == length(metric.trend) and
               Enum.all?(metric.trend_labels, &is_binary/1)
           end)

    refute Map.has_key?(Enum.find(kpis.hero, &(&1.key == :match_completion_rate)), :trend)

    all_time = Insights.kpi_dashboard(:all)
    assert all_time.range_label == "All time"
    assert all_time.comparison_label == "All-time view"
    assert Enum.all?(all_time.hero, &is_nil(&1.previous))
  end

  test "kpi_dashboard counts completed rides, revenue, CO2 and time-to-match", context do
    trip = Fixtures.trip!(context.driver, context.vehicle)

    {:ok, {:pending_driver, booking}} =
      Transit.request_booking(context.traveler, trip.id, Fixtures.booking_params())

    {:ok, accepted} = Transit.accept_booking(context.driver, booking.id)
    {:ok, _} = Transit.verify_meetup_pin(context.driver, accepted.id, accepted.meetup_pin)
    {:ok, completed} = Transit.complete_booking(context.traveler, accepted.id)

    kpis = Insights.kpi_dashboard(:"30d")

    completed_metric = Enum.find(kpis.hero, &(&1.key == :completed_rides))
    revenue_metric = Enum.find(kpis.hero, &(&1.key == :stage_fee_revenue))
    co2_metric = Enum.find(kpis.hero, &(&1.key == :co2_saved_kg))
    match_metric = Enum.find(kpis.hero, &(&1.key == :match_completion_rate))
    time_metric = Enum.find(kpis.secondary, &(&1.key == :median_time_to_match))

    assert completed_metric.value == 1
    assert Decimal.compare(revenue_metric.value, Decimal.new("0")) == :gt
    assert Decimal.equal?(co2_metric.value, completed.co2_saved_kg)
    assert match_metric.value == 100
    assert is_number(time_metric.value)
    assert time_metric.value >= 0
  end
end
