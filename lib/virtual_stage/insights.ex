defmodule VirtualStage.Insights do
  @moduledoc """
  Admin AI operations: daily route demand/supply digests and flagged booking
  dispute dossiers.
  """

  import Ecto.Query, warn: false

  alias VirtualStage.Repo
  alias VirtualStage.Accounts.User
  alias VirtualStage.Billing.WalletTransaction
  alias VirtualStage.Insights.AdminAiInsight
  alias VirtualStage.Transit.{Booking, Review, RouteAlert, Trip}

  def latest_daily_digest do
    Repo.one(
      from i in AdminAiInsight,
        order_by: [desc: i.insight_date],
        limit: 1
    )
  end

  def list_digests(limit \\ 7) do
    Repo.all(
      from i in AdminAiInsight,
        order_by: [desc: i.insight_date],
        limit: ^limit
    )
  end

  def count_digests, do: Repo.aggregate(AdminAiInsight, :count)

  @doc """
  Bookings that need an ops review: 5+ failed PIN attempts or an AI dossier.
  """
  def flagged_bookings(limit \\ 20) do
    Repo.all(
      from b in Booking,
        where: b.pin_attempts >= 5 or not is_nil(b.ai_dispute_dossier),
        order_by: [desc: b.updated_at],
        limit: ^limit,
        preload: [:traveler, trip: [:driver, :vehicle]]
    )
  end

  @doc """
  Aggregates unmatched traveler searches against open trip supply per corridor.
  """
  def corridor_stats(date \\ Date.utc_today()) do
    window_start = DateTime.new!(date, ~T[00:00:00], "Etc/UTC")
    window_end = DateTime.add(window_start, 2, :day)

    demand_rows =
      Repo.all(
        from a in RouteAlert,
          where: a.fulfilled == false,
          where: a.desired_time >= ^window_start and a.desired_time < ^window_end,
          select: {a.origin_name, a.destination_name}
      )

    supply_rows =
      Repo.all(
        from t in Trip,
          where: t.status in [:open, :full],
          where: t.departure_time >= ^window_start and t.departure_time < ^window_end,
          select: {t.origin_name, t.destination_name}
      )

    demand = Enum.frequencies(demand_rows)
    supply = Enum.frequencies(supply_rows)

    (Map.keys(demand) ++ Map.keys(supply))
    |> Enum.uniq()
    |> Enum.map(fn {origin, destination} ->
      demand_count = Map.get(demand, {origin, destination}, 0)
      supply_count = Map.get(supply, {origin, destination}, 0)

      %{
        name: "#{origin} â†’ #{destination}",
        origin: origin,
        destination: destination,
        demand: demand_count,
        supply: supply_count,
        gap: max(demand_count - supply_count, 0)
      }
    end)
    |> Enum.sort_by(& &1.gap, :desc)
  end

  @doc """
  Generates and persists today's digest (called by the Oban cron worker and the
  admin "refresh now" action).
  """
  def generate_daily_digest(date \\ Date.utc_today()) do
    stats = %{
      date: Date.to_iso8601(date),
      corridors: corridor_stats(date),
      unmatched_alerts: count_unmatched_alerts(),
      open_trips: Repo.aggregate(from(t in Trip, where: t.status == :open), :count)
    }

    with {:ok, %{} = result} <- VirtualStage.Services.AI.route_demand_digest(stats) do
      summary = result["summary_markdown"] || result[:summary_markdown] || "No digest generated."
      corridors = result["top_corridors"] || result[:top_corridors] || []

      %AdminAiInsight{}
      |> AdminAiInsight.changeset(%{
        insight_date: date,
        summary_markdown: summary,
        top_corridors: corridors
      })
      |> Repo.insert(
        on_conflict: [set: [summary_markdown: summary, top_corridors: corridors]],
        conflict_target: :insight_date
      )
    end
  end

  def count_unmatched_alerts do
    Repo.aggregate(from(a in RouteAlert, where: a.fulfilled == false), :count)
  end

  @doc """
  A summary of platform activity for the admin dashboard.
  """
  def platform_stats do
    %{
      users: Repo.aggregate(VirtualStage.Accounts.User, :count),
      trips: Repo.aggregate(Trip, :count),
      open_trips: Repo.aggregate(from(t in Trip, where: t.status == :open), :count),
      bookings: Repo.aggregate(Booking, :count),
      active_rides:
        Repo.aggregate(from(b in Booking, where: b.status in [:accepted, :in_transit]), :count),
      unmatched_alerts: count_unmatched_alerts(),
      revenue_kes: revenue_kes()
    }
  end

  @kpi_ranges [:"7d", :"30d", :"90d", :all]

  @doc "Allowed windows for the marketplace KPI dashboard."
  def kpi_ranges, do: @kpi_ranges

  @doc """
  High-level marketplace health for a window (`:"7d"`, `:"30d"`, `:"90d"`, `:all`).

  Each hero/secondary metric carries its previous-window value plus both a
  percentage change and (for rates) a percentage-point change, so the LiveView
  can render direction without recomputing.
  """
  def kpi_dashboard(range \\ :"30d") when range in @kpi_ranges do
    now = DateTime.utc_now()
    {window_start, previous_start} = kpi_window(range, now)
    current = kpi_snapshot(window_start, now)
    previous = if previous_start, do: kpi_snapshot(previous_start, window_start), else: nil

    trends = kpi_trends(range, window_start, now)

    %{
      range: range,
      range_label: kpi_range_label(range),
      comparison_label: kpi_comparison_label(range),
      hero:
        [
          kpi_metric(
            :completed_rides,
            "Completed rides",
            current.completed_rides,
            prev(previous, :completed_rides),
            :number
          ),
          kpi_metric(
            :stage_fee_revenue,
            "Stage-fee revenue",
            current.revenue,
            prev(previous, :revenue),
            :money
          ),
          kpi_metric(
            :match_completion_rate,
            "Match â†’ completion",
            current.match_completion_rate,
            prev(previous, :match_completion_rate),
            :percent
          ),
          kpi_metric(
            :seat_fill_rate,
            "Seat fill rate",
            current.seat_fill_rate,
            prev(previous, :seat_fill_rate),
            :percent
          ),
          kpi_metric(
            :repeat_rider_rate,
            "Repeat rider rate",
            current.repeat_rider_rate,
            prev(previous, :repeat_rider_rate),
            :percent
          ),
          kpi_metric(
            :co2_saved_kg,
            "COâ‚‚ avoided",
            current.co2_saved_kg,
            prev(previous, :co2_saved_kg),
            :kg
          )
        ]
        |> with_trends(trends),
      secondary: [
        kpi_metric(
          :new_users,
          "New users",
          current.new_users,
          prev(previous, :new_users),
          :number
        ),
        kpi_metric(
          :driver_activation_rate,
          "Driver activation",
          current.driver_activation_rate,
          prev(previous, :driver_activation_rate),
          :percent
        ),
        kpi_metric(
          :median_time_to_match,
          "Median time to match",
          current.median_time_to_match,
          prev(previous, :median_time_to_match),
          :minutes
        ),
        kpi_metric(
          :unmatched_demand_ratio,
          "Unmatched demand",
          current.unmatched_demand_ratio,
          prev(previous, :unmatched_demand_ratio),
          :multiple
        ),
        kpi_metric(
          :refund_rate,
          "Refund rate",
          current.refund_rate,
          prev(previous, :refund_rate),
          :percent
        ),
        kpi_metric(
          :incident_rate,
          "Incidents / 1k rides",
          current.incident_rate,
          prev(previous, :incident_rate),
          :rate
        )
      ]
    }
  end

  defp prev(nil, _key), do: nil
  defp prev(snapshot, key), do: Map.get(snapshot, key)

  defp kpi_window(:all, _now), do: {~U[2000-01-01 00:00:00Z], nil}

  defp kpi_window(range, now) do
    days =
      case range do
        :"7d" -> 7
        :"30d" -> 30
        :"90d" -> 90
      end

    window_start = DateTime.add(now, -days * 86_400, :second)
    previous_start = DateTime.add(window_start, -days * 86_400, :second)

    {window_start, previous_start}
  end

  defp kpi_range_label(:"7d"), do: "Last 7 days"
  defp kpi_range_label(:"30d"), do: "Last 30 days"
  defp kpi_range_label(:"90d"), do: "Last 90 days"
  defp kpi_range_label(:all), do: "All time"

  defp kpi_comparison_label(:all), do: "All-time view"
  defp kpi_comparison_label(:"7d"), do: "vs previous 7 days"
  defp kpi_comparison_label(:"30d"), do: "vs previous 30 days"
  defp kpi_comparison_label(:"90d"), do: "vs previous 90 days"

  defp kpi_snapshot(window_start, window_end) do
    completed_rides =
      Repo.aggregate(
        from(b in Booking,
          where: b.completed_at >= ^window_start and b.completed_at < ^window_end
        ),
        :count
      )

    accepted_rides =
      Repo.aggregate(
        from(b in Booking,
          where: b.accepted_at >= ^window_start and b.accepted_at < ^window_end
        ),
        :count
      )

    seats_booked =
      Repo.one(
        from b in Booking,
          where: b.completed_at >= ^window_start and b.completed_at < ^window_end,
          select: coalesce(sum(b.seats_booked), 0)
      )
      |> to_int()

    seats_offered =
      Repo.one(
        from t in Trip,
          where: t.inserted_at >= ^window_start and t.inserted_at < ^window_end,
          select: coalesce(sum(t.total_seats), 0)
      )
      |> to_int()

    women_only_seats =
      Repo.one(
        from t in Trip,
          where:
            t.women_only == true and t.inserted_at >= ^window_start and
              t.inserted_at < ^window_end,
          select: coalesce(sum(t.total_seats), 0)
      )
      |> to_int()

    rides_per_rider =
      Repo.all(
        from b in Booking,
          where: b.completed_at >= ^window_start and b.completed_at < ^window_end,
          group_by: b.traveler_id,
          select: count(b.id)
      )

    riders = length(rides_per_rider)
    repeat_riders = Enum.count(rides_per_rider, &(&1 >= 2))

    revenue =
      sum_kes(
        from b in Booking,
          where: b.completed_at >= ^window_start and b.completed_at < ^window_end,
          join: t in assoc(b, :trip),
          select: coalesce(sum(b.traveler_fee_paid_kes + t.stage_fee_paid_kes), 0)
      )

    co2_kg =
      sum_kes(
        from b in Booking,
          where: b.completed_at >= ^window_start and b.completed_at < ^window_end,
          select: coalesce(sum(b.co2_saved_kg), 0)
      )

    refunds =
      Repo.aggregate(
        from(w in WalletTransaction,
          where:
            w.type == :decline_refund_credit and w.inserted_at >= ^window_start and
              w.inserted_at < ^window_end
        ),
        :count
      )

    flagged =
      Repo.aggregate(
        from(b in Booking,
          where:
            (b.pin_attempts >= 5 or not is_nil(b.ai_dispute_dossier)) and
              b.updated_at >= ^window_start and b.updated_at < ^window_end
        ),
        :count
      )

    unmatched =
      Repo.aggregate(
        from(a in RouteAlert,
          where:
            a.fulfilled == false and a.inserted_at >= ^window_start and
              a.inserted_at < ^window_end
        ),
        :count
      )

    verified_drivers =
      Repo.aggregate(
        from(u in User, where: u.role == :user and u.kyc_status == :verified),
        :count
      )

    active_drivers =
      Repo.one(
        from(t in Trip,
          where: t.inserted_at >= ^window_start and t.inserted_at < ^window_end,
          select: count(t.driver_id, :distinct)
        )
      ) || 0

    match_pairs =
      Repo.all(
        from b in Booking,
          where:
            not is_nil(b.accepted_at) and b.accepted_at >= ^window_start and
              b.accepted_at < ^window_end,
          select: {b.inserted_at, b.accepted_at}
      )

    %{
      completed_rides: completed_rides,
      accepted_rides: accepted_rides,
      revenue: revenue,
      co2_saved_kg: co2_kg,
      seats_booked: seats_booked,
      seats_offered: seats_offered,
      women_only_seats: women_only_seats,
      riders: riders,
      repeat_riders: repeat_riders,
      new_users:
        Repo.aggregate(
          from(u in User,
            where: u.inserted_at >= ^window_start and u.inserted_at < ^window_end
          ),
          :count
        ),
      verified_drivers: verified_drivers,
      active_drivers: active_drivers,
      refunds: refunds,
      flagged: flagged,
      unmatched: unmatched,
      median_time_to_match: median_minutes(match_pairs),
      match_completion_rate: percent(completed_rides, accepted_rides),
      seat_fill_rate: percent(seats_booked, seats_offered),
      repeat_rider_rate: percent(repeat_riders, riders),
      women_only_supply_share: percent(women_only_seats, seats_offered),
      driver_activation_rate: percent(active_drivers, verified_drivers),
      unmatched_demand_ratio: percent(unmatched, completed_rides),
      refund_rate: percent(refunds, accepted_rides),
      incident_rate: incident_rate(flagged, completed_rides)
    }
  end

  defp kpi_metric(key, label, value, previous, format) do
    %{
      key: key,
      label: label,
      value: value,
      previous: previous,
      format: format,
      delta_pct: percent_change(value, previous),
      delta_pp: percentage_points(value, previous, format)
    }
  end

  defp percent_change(_value, nil), do: nil

  defp percent_change(value, %Decimal{} = previous),
    do: percent_change(value, Decimal.to_float(previous))

  defp percent_change(%Decimal{} = value, previous),
    do: percent_change(Decimal.to_float(value), previous)

  defp percent_change(_value, previous) when not is_number(previous) or previous == 0, do: nil
  defp percent_change(value, previous), do: round((value - previous) / previous * 100)

  defp percentage_points(_value, nil, _format), do: nil

  defp percentage_points(_value, _previous, format)
       when format not in [:percent, :rate, :multiple], do: nil

  defp percentage_points(value, previous, _format) do
    Float.round((value - previous) / 1, 1)
  end

  defp median_minutes([]), do: nil

  defp median_minutes(pairs) do
    minutes =
      pairs
      |> Enum.map(fn {inserted_at, accepted_at} ->
        max(DateTime.diff(accepted_at, inserted_at, :second), 0) / 60
      end)
      |> Enum.sort()

    count = length(minutes)

    median =
      if rem(count, 2) == 0 do
        (Enum.at(minutes, div(count, 2) - 1) + Enum.at(minutes, div(count, 2))) / 2
      else
        Enum.at(minutes, div(count, 2))
      end

    Float.round(median / 1, 1)
  end

  defp incident_rate(_flagged, 0), do: 0.0
  defp incident_rate(flagged, completed), do: Float.round(flagged / completed * 1000, 2)

  defp percent(_numerator, 0), do: 0
  defp percent(numerator, denominator), do: round(numerator / denominator * 100)

  @doc """
  Everything the `/admin/analytics` dashboard needs: marketplace size, supply,
  demand, booking funnel, stage-fee money and trust signals.
  """
  def platform_analytics do
    now = DateTime.utc_now()
    week_start = DateTime.add(now, -7, :day)

    bookings_by_status =
      Repo.all(
        from b in Booking,
          group_by: b.status,
          select: {b.status, count(b.id)}
      )
      |> Map.new()

    accepted_bookings =
      Enum.sum(
        for status <- [:accepted, :in_transit, :completed],
            do: Map.get(bookings_by_status, status, 0)
      )

    bookings_total = Repo.aggregate(Booking, :count)
    completed_bookings = Map.get(bookings_by_status, :completed, 0)
    verified_users = Repo.aggregate(from(u in User, where: u.kyc_status == :verified), :count)
    total_users = Repo.aggregate(User, :count)

    drivers =
      Repo.aggregate(
        from(u in User, where: u.kyc_status == :verified and not is_nil(u.pochi_phone_number)),
        :count
      )

    seats_offered =
      Repo.one(from t in Trip, select: coalesce(sum(t.total_seats), 0)) |> to_int()

    seats_booked =
      Repo.one(
        from b in Booking,
          where: b.status in [:accepted, :in_transit, :completed],
          select: coalesce(sum(b.seats_booked), 0)
      )
      |> to_int()

    traveler_fees =
      sum_kes(
        from b in Booking,
          where: b.status in [:accepted, :in_transit, :completed],
          select: coalesce(sum(b.traveler_fee_paid_kes), 0)
      )

    stage_fees =
      sum_kes(
        from t in Trip,
          where: t.status in [:open, :full, :in_progress, :completed],
          select: coalesce(sum(t.stage_fee_paid_kes), 0)
      )

    %{
      users: %{
        total: total_users,
        verified: verified_users,
        drivers: drivers,
        admins: Repo.aggregate(from(u in User, where: u.role == :admin), :count),
        new_7d: Repo.aggregate(from(u in User, where: u.inserted_at >= ^week_start), :count),
        pending_kyc: max(total_users - verified_users, 0)
      },
      supply: %{
        trips: Repo.aggregate(Trip, :count),
        open: Map.get(trip_status_counts(), :open, 0),
        upcoming:
          Repo.aggregate(
            from(t in Trip,
              where: t.status in [:open, :full] and t.departure_time >= ^now
            ),
            :count
          ),
        seats_offered: seats_offered,
        women_only: Repo.aggregate(from(t in Trip, where: t.women_only == true), :count),
        fill_rate: rate(seats_booked, seats_offered)
      },
      demand: %{
        alerts: Repo.aggregate(RouteAlert, :count),
        unmatched: count_unmatched_alerts(),
        top_routes: corridor_stats() |> Enum.take(5)
      },
      bookings: %{
        total: bookings_total,
        pending_payment: Map.get(bookings_by_status, :pending_payment, 0),
        pending_driver: Map.get(bookings_by_status, :pending_driver, 0),
        active:
          Map.get(bookings_by_status, :accepted, 0) +
            Map.get(bookings_by_status, :in_transit, 0),
        completed: completed_bookings,
        declined: Map.get(bookings_by_status, :declined, 0),
        cancelled: Map.get(bookings_by_status, :cancelled, 0),
        seats_booked: seats_booked,
        acceptance_rate: rate(accepted_bookings, bookings_total),
        completion_rate: rate(completed_bookings, accepted_bookings)
      },
      money: %{
        traveler_fees: traveler_fees,
        driver_fees: stage_fees,
        total_fees: Decimal.add(traveler_fees, stage_fees),
        refunds:
          sum_kes(
            from w in WalletTransaction,
              where: w.type == :decline_refund_credit,
              select: coalesce(sum(w.amount_kes), 0)
          ),
        topups:
          sum_kes(
            from w in WalletTransaction,
              where: w.type == :topup,
              select: coalesce(sum(w.amount_kes), 0)
          ),
        wallet_balances:
          sum_kes(
            from u in User,
              select: coalesce(sum(u.wallet_balance_kes), 0)
          )
      },
      safety: %{
        flagged:
          Repo.aggregate(
            from(b in Booking,
              where: b.pin_attempts >= 5 or not is_nil(b.ai_dispute_dossier)
            ),
            :count
          ),
        pin_locked: Repo.aggregate(from(b in Booking, where: b.pin_attempts >= 5), :count),
        reviews: Repo.aggregate(Review, :count),
        avg_rating: avg_rating()
      },
      activity: daily_activity(now),
      generated_at: DateTime.truncate(now, :second)
    }
  end

  def revenue_kes do
    traveler_fees =
      sum_kes(
        from b in Booking,
          where: b.status in [:accepted, :in_transit, :completed],
          select: coalesce(sum(b.traveler_fee_paid_kes), 0)
      )

    stage_fees =
      sum_kes(
        from t in Trip,
          where: t.status in [:open, :full, :in_progress, :completed],
          select: coalesce(sum(t.stage_fee_paid_kes), 0)
      )

    Decimal.add(traveler_fees, stage_fees)
  end

  defp trip_status_counts do
    Repo.all(
      from t in Trip,
        group_by: t.status,
        select: {t.status, count(t.id)}
    )
    |> Map.new()
  end

  defp sum_kes(query) do
    case Repo.one(query) do
      nil -> Decimal.new("0")
      %Decimal{} = amount -> amount
      amount when is_integer(amount) -> Decimal.new(amount)
    end
  end

  defp avg_rating do
    case Repo.one(from r in Review, select: coalesce(avg(r.rating), 0)) do
      %Decimal{} = rating -> Decimal.to_float(rating)
      rating when is_number(rating) -> rating / 1
      _ -> 0.0
    end
  end

  defp to_int(nil), do: 0
  defp to_int(%Decimal{} = amount), do: Decimal.to_integer(Decimal.round(amount, 0))
  defp to_int(value) when is_integer(value), do: value

  defp rate(_numerator, 0), do: 0
  defp rate(numerator, denominator), do: round(numerator / denominator * 100)

  defp daily_activity(now) do
    today = DateTime.to_date(now)

    for offset <- 6..0//-1 do
      date = Date.add(today, -offset)
      start = DateTime.new!(date, ~T[00:00:00], "Etc/UTC")
      stop = DateTime.add(start, 1, :day)

      %{
        date: date,
        label: Calendar.strftime(date, "%a"),
        bookings:
          Repo.aggregate(
            from(b in Booking, where: b.inserted_at >= ^start and b.inserted_at < ^stop),
            :count
          ),
        trips:
          Repo.aggregate(
            from(t in Trip, where: t.inserted_at >= ^start and t.inserted_at < ^stop),
            :count
          ),
        users:
          Repo.aggregate(
            from(u in User, where: u.inserted_at >= ^start and u.inserted_at < ^stop),
            :count
          )
      }
    end
  end

  defp with_trends(metrics, trends) do
    Enum.map(metrics, fn metric ->
      case Map.get(trends, metric.key) do
        nil ->
          metric

        %{values: values, labels: labels} ->
          metric
          |> Map.put(:trend, values)
          |> Map.put(:trend_labels, labels)
      end
    end)
  end

  defp kpi_trends(range, window_start, now) do
    {unit, trend_start} = kpi_trend_start(range, window_start, now)
    buckets = kpi_buckets(unit, trend_start, now)
    completed_rows = kpi_completed_rows(trend_start, now)
    trip_rows = kpi_trip_rows(trend_start, now)

    completed_rides = bucket_sum(buckets, unit, completed_rows, fn _row -> 1 end)
    revenue = bucket_sum(buckets, unit, completed_rows, fn row -> Decimal.to_float(row.fee) end)
    co2 = bucket_sum(buckets, unit, completed_rows, fn row -> Decimal.to_float(row.co2) end)
    seats_booked = bucket_sum(buckets, unit, completed_rows, & &1.seats)
    seats_offered = bucket_sum(buckets, unit, trip_rows, & &1.seats)

    seat_fill =
      Enum.zip_with(seats_booked, seats_offered, fn booked, offered ->
        if offered > 0, do: round(booked / offered * 100), else: 0
      end)

    labels = Enum.map(buckets, &bucket_label(&1, unit))

    %{
      completed_rides: %{values: completed_rides, labels: labels},
      stage_fee_revenue: %{values: revenue, labels: labels},
      seat_fill_rate: %{values: seat_fill, labels: labels},
      co2_saved_kg: %{values: Enum.map(co2, &Float.round(&1 / 1, 2)), labels: labels}
    }
  end

  defp bucket_label(%Date{} = date, :day) do
    "#{month_abbr(date.month)} #{date.day}"
  end

  defp bucket_label(%Date{} = date, :week) do
    "Wk of #{month_abbr(date.month)} #{date.day}"
  end

  defp bucket_label({year, month}, :month) do
    "#{month_abbr(month)} #{year}"
  end

  defp month_abbr(month) do
    Enum.at(~w(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec), month - 1)
  end

  defp kpi_trend_start(:all, _window_start, now) do
    {:month, DateTime.add(now, -365 * 86_400, :second)}
  end

  defp kpi_trend_start(:"90d", window_start, _now), do: {:week, window_start}
  defp kpi_trend_start(_range, window_start, _now), do: {:day, window_start}

  defp kpi_buckets(:day, start_at, now) do
    start_date = DateTime.to_date(start_at)
    today = DateTime.to_date(now)

    Date.range(start_date, today)
    |> Enum.map(& &1)
  end

  defp kpi_buckets(:week, start_at, now) do
    start_week = Date.beginning_of_week(DateTime.to_date(start_at), :monday)
    end_week = Date.beginning_of_week(DateTime.to_date(now), :monday)

    Date.range(start_week, end_week, 7)
    |> Enum.map(& &1)
  end

  defp kpi_buckets(:month, start_at, now) do
    start_date = DateTime.to_date(start_at)
    end_date = DateTime.to_date(now)

    Date.range(Date.beginning_of_month(start_date), Date.beginning_of_month(end_date), 1)
    |> Enum.filter(&(&1.day == 1))
    |> Enum.map(&{&1.year, &1.month})
  end

  defp bucket_key(%DateTime{} = value, :day), do: DateTime.to_date(value)

  defp bucket_key(%DateTime{} = value, :week),
    do: Date.beginning_of_week(DateTime.to_date(value), :monday)

  defp bucket_key(%DateTime{} = value, :month) do
    date = DateTime.to_date(value)
    {date.year, date.month}
  end

  defp bucket_sum(buckets, unit, rows, mapper) do
    index = buckets |> Enum.with_index() |> Map.new()

    rows
    |> Enum.reduce(List.duplicate(0, length(buckets)), fn row, acc ->
      key = bucket_key(row.at, unit)

      case Map.fetch(index, key) do
        {:ok, position} -> List.update_at(acc, position, &(&1 + mapper.(row)))
        :error -> acc
      end
    end)
  end

  defp kpi_completed_rows(start_at, end_at) do
    Repo.all(
      from b in Booking,
        where: b.completed_at >= ^start_at and b.completed_at < ^end_at,
        select: %{
          at: b.completed_at,
          seats: b.seats_booked,
          co2: b.co2_saved_kg,
          fee:
            b.traveler_fee_paid_kes +
              fragment(
                "COALESCE((SELECT stage_fee_paid_kes FROM trips WHERE id = ?), 0)",
                b.trip_id
              )
        }
    )
  end

  defp kpi_trip_rows(start_at, end_at) do
    Repo.all(
      from t in Trip,
        where: t.inserted_at >= ^start_at and t.inserted_at < ^end_at,
        select: %{at: t.inserted_at, seats: t.total_seats}
    )
  end
end
