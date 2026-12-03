defmodule VirtualStage.Insights do
  @moduledoc """
  Admin AI operations: daily route demand/supply digests and flagged booking
  dispute dossiers.
  """

  import Ecto.Query, warn: false

  alias VirtualStage.Repo
  alias VirtualStage.Insights.AdminAiInsight
  alias VirtualStage.Transit.{Booking, RouteAlert, Trip}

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

  def revenue_kes do
    Repo.one(
      from b in Booking,
        where: b.status in [:accepted, :in_transit, :completed],
        select: coalesce(sum(b.traveler_fee_paid_kes + b.driver_fee_paid_kes), 0)
    )
  end
end
