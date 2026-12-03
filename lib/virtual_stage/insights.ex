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
        name: "#{origin} → #{destination}",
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

    driver_fees =
      sum_kes(
        from b in Booking,
          where: b.status in [:accepted, :in_transit, :completed],
          select: coalesce(sum(b.driver_fee_paid_kes), 0)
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
        women_only:
          Repo.aggregate(from(t in Trip, where: t.women_only == true), :count),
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
        driver_fees: driver_fees,
        total_fees: Decimal.add(traveler_fees, driver_fees),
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
    Repo.one(
      from b in Booking,
        where: b.status in [:accepted, :in_transit, :completed],
        select: coalesce(sum(b.traveler_fee_paid_kes + b.driver_fee_paid_kes), 0)
    )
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
end
