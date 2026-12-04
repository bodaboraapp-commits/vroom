defmodule VirtualStage.Admin do
  @moduledoc """
  Read-only operator queries for the admin console: dashboard activity, the
  driving/riding sides of the marketplace and third-party integration status.

  Nothing here mutates data — pricing and settings live in `VirtualStage.Billing`.
  """

  import Ecto.Query, warn: false

  alias VirtualStage.Accounts.User
  alias VirtualStage.Repo
  alias VirtualStage.Transit.{Booking, Trip, Vehicle}

  @doc "Latest bookings with their traveler and trip/driver preloaded."
  def recent_bookings(limit \\ 8) do
    Repo.all(
      from b in Booking,
        order_by: [desc: b.inserted_at],
        limit: ^limit,
        preload: [:traveler, trip: [:driver]]
    )
  end

  @stage_statuses [:open, :full, :in_progress, :completed, :cancelled]

  @doc "All platform stages (newest departures first), optionally filtered by status."
  def stages(limit \\ 50, status \\ :all) do
    query =
      from t in Trip,
        order_by: [desc: t.departure_time],
        limit: ^limit,
        preload: [:driver, :vehicle]

    query =
      if status in @stage_statuses do
        where(query, [t], t.status == ^status)
      else
        query
      end

    Repo.all(query)
  end

  @doc "Stage counts for the admin stages dashboard."
  def stage_stats do
    counts =
      Repo.all(
        from t in Trip,
          group_by: t.status,
          select: {t.status, count(t.id)}
      )
      |> Map.new()

    total = counts |> Map.values() |> Enum.sum()

    %{
      total: total,
      open: Map.get(counts, :open, 0),
      full: Map.get(counts, :full, 0),
      in_progress: Map.get(counts, :in_progress, 0),
      completed: Map.get(counts, :completed, 0),
      cancelled: Map.get(counts, :cancelled, 0)
    }
  end

  @doc "Latest stages with driver and vehicle preloaded."
  def recent_trips(limit \\ 8) do
    Repo.all(
      from t in Trip,
        order_by: [desc: t.inserted_at],
        limit: ^limit,
        preload: [:driver, :vehicle]
    )
  end

  @doc "Booking counts grouped by status for the admin riding table."
  def booking_stats do
    counts =
      Repo.all(
        from b in Booking,
          group_by: b.status,
          select: {b.status, count(b.id)}
      )
      |> Map.new()

    %{
      total: counts |> Map.values() |> Enum.sum(),
      pending_payment: Map.get(counts, :pending_payment, 0),
      pending_driver: Map.get(counts, :pending_driver, 0),
      accepted: Map.get(counts, :accepted, 0),
      in_transit: Map.get(counts, :in_transit, 0),
      declined: Map.get(counts, :declined, 0),
      completed: Map.get(counts, :completed, 0),
      cancelled: Map.get(counts, :cancelled, 0)
    }
  end

  @doc "Drivers on the platform (anyone with a vehicle or a Pochi number)."
  def drivers(limit \\ 20) do
    Repo.all(
      from u in User,
        where:
          u.role == :user and
            (not is_nil(u.pochi_phone_number) or u.kyc_status == :verified),
        order_by: [desc: u.inserted_at],
        limit: ^limit
    )
  end

  @doc "Drivers paired with their vehicle, using one extra query instead of N+1."
  def drivers_with_vehicles(limit \\ 20) do
    drivers = drivers(limit)
    driver_ids = Enum.map(drivers, & &1.id)

    vehicles_by_driver =
      if driver_ids == [] do
        %{}
      else
        from(v in Vehicle, where: v.driver_id in ^driver_ids)
        |> Repo.all()
        |> Enum.group_by(& &1.driver_id)
        |> Map.new(fn {driver_id, vehicles} -> {driver_id, List.first(vehicles)} end)
      end

    Enum.map(drivers, &{&1, Map.get(vehicles_by_driver, &1.id)})
  end

  @doc "Riders on the platform."
  def riders(limit \\ 20) do
    Repo.all(
      from u in User,
        where: u.role == :user,
        order_by: [desc: u.inserted_at],
        limit: ^limit
    )
  end

  @doc """
  Platform-wide climate impact: CO₂ avoided, solo cars removed, litres of fuel
  saved and the top five greenest completed corridors.
  """
  def climate_stats do
    co2_kg =
      Repo.one(from u in User, select: coalesce(sum(u.total_co2_saved_kg), 0))
      |> decimal()

    solo_cars =
      Repo.one(from u in User, select: coalesce(sum(u.total_shared_rides), 0))
      |> int()

    top_corridors =
      Repo.all(
        from b in Booking,
          join: t in Trip,
          on: t.id == b.trip_id,
          where: b.status == :completed and b.co2_saved_kg > 0,
          group_by: [t.origin_name, t.destination_name],
          order_by: [desc: coalesce(sum(b.co2_saved_kg), 0)],
          limit: 5,
          select: %{
            origin: t.origin_name,
            destination: t.destination_name,
            co2_kg: coalesce(sum(b.co2_saved_kg), 0),
            rides: count(b.id)
          }
      )
      |> Enum.map(fn row ->
        %{
          name: "#{row.origin} → #{row.destination}",
          origin: row.origin,
          destination: row.destination,
          co2_kg: decimal(row.co2_kg),
          rides: int(row.rides)
        }
      end)

    %{
      co2_kg: co2_kg,
      metric_tons: VirtualStage.Impact.total_tonnes(co2_kg),
      solo_cars_removed: solo_cars,
      litres_saved: VirtualStage.Impact.litres_saved(co2_kg),
      trees_equivalent:
        co2_kg
        |> Decimal.div(Decimal.new("20.0"))
        |> Decimal.round(0, :floor)
        |> Decimal.to_integer(),
      top_corridors: top_corridors
    }
  end

  @doc """
  ESG rows grouped by the verified corporate/university domain. Only aggregate
  counters leave the platform — never names, phones or GPS.
  """
  def esg_rows do
    Repo.all(
      from u in User,
        where:
          not is_nil(u.verified_org_domain) and u.verified_org_domain != "" and
            (u.total_shared_rides > 0 or u.total_co2_saved_kg > 0),
        group_by: u.verified_org_domain,
        order_by: [desc: coalesce(sum(u.total_co2_saved_kg), 0)],
        select: %{
          org_domain: u.verified_org_domain,
          verified_users: count(u.id),
          shared_rides: coalesce(sum(u.total_shared_rides), 0),
          co2_saved_kg: coalesce(sum(u.total_co2_saved_kg), 0)
        }
    )
    |> Enum.map(fn row ->
      co2 = decimal(row.co2_saved_kg)

      %{
        org_domain: row.org_domain,
        verified_users: int(row.verified_users),
        shared_rides: int(row.shared_rides),
        co2_saved_kg: co2,
        trees_equivalent:
          co2
          |> Decimal.div(Decimal.new("20.0"))
          |> Decimal.round(0, :floor)
          |> Decimal.to_integer()
      }
    end)
  end

  @doc "CSV export for corporate/university ESG reporting."
  def esg_csv do
    rows = esg_rows()

    total_co2 = Enum.reduce(rows, Decimal.new("0.00"), &Decimal.add(&2, &1.co2_saved_kg))
    total_rides = Enum.reduce(rows, 0, &(&2 + &1.shared_rides))
    total_trees = Enum.reduce(rows, 0, &(&2 + &1.trees_equivalent))

    header = "org_domain,verified_users,shared_rides,co2_saved_kg,trees_equivalent"

    body =
      rows
      |> Enum.map_join("\n", fn row ->
        [
          csv_cell(row.org_domain),
          row.verified_users,
          row.shared_rides,
          Decimal.round(row.co2_saved_kg, 2),
          row.trees_equivalent
        ]
        |> Enum.join(",")
      end)

    total_row =
      ["TOTAL", "", total_rides, Decimal.round(total_co2, 2), total_trees]
      |> Enum.join(",")

    [header, body, total_row]
    |> Enum.reject(&(&1 == ""))
    |> Enum.join("\n")
    |> Kernel.<>("\n")
  end

  @doc """
  Status of every external provider the platform talks to. Secrets are never
  returned — only the provider module, its mode (live/simulated/missing) and the
  required environment variable names.
  """
  def integration_status do
    services = Application.get_env(:virtual_stage, :services, [])
    ai = Application.get_env(:virtual_stage, :ai, [])

    [
      %{
        key: :sms,
        name: "Africa's Talking SMS",
        module: get_in(services, [:sms]),
        purpose: "Login OTPs and critical-alert SMS fallback",
        env: ["AFRICAS_TALKING_API_KEY", "AFRICAS_TALKING_USERNAME"],
        mode: mode(get_in(services, [:sms]))
      },
      %{
        key: :payments,
        name: "Safaricom Daraja",
        module: get_in(services, [:payments]),
        purpose: "M-Pesa STK Push for stage fees and wallet top-ups",
        env: [
          "DARAJA_CONSUMER_KEY",
          "DARAJA_CONSUMER_SECRET",
          "DARAJA_SHORTCODE",
          "DARAJA_PASSKEY"
        ],
        mode: mode(get_in(services, [:payments]))
      },
      %{
        key: :kyc,
        name: "Smile ID KYC",
        module: get_in(services, [:kyc]),
        purpose: "Selfie and ID verification for drivers",
        env: ["SMILE_ID_API_KEY", "SMILE_ID_PARTNER_ID"],
        mode: mode(get_in(services, [:kyc]))
      },
      %{
        key: :push,
        name: "Web Push (VAPID)",
        module: get_in(services, [:push]),
        purpose: "Match, PIN and ride alerts to installed PWAs",
        env: ["VAPID_PUBLIC_KEY", "VAPID_PRIVATE_KEY"],
        mode: mode(get_in(services, [:push]))
      },
      %{
        key: :routing,
        name: "Google Maps / Directions",
        module: get_in(services, [:routing]),
        purpose: "Places search and corridor polylines",
        env: ["GOOGLE_MAPS_API_KEY"],
        mode: mode(get_in(services, [:routing]))
      },
      %{
        key: :ai,
        name: "AI provider",
        module: ai[:provider] || VirtualStage.Services.AI.OpenAI,
        purpose: "Fuel advisor, NL search, chat guard, digests and dossiers",
        env: ["AI_API_KEY", "AI_BASE_URL"],
        mode: if(ai[:api_key] in [nil, ""], do: :simulated, else: :live)
      }
    ]
    |> Enum.map(fn integration ->
      Map.merge(integration, %{
        module_label: module_label(integration.module),
        env_status: Enum.map(integration.env, &{&1, not is_nil(System.get_env(&1))})
      })
    end)
  end

  defp mode(nil), do: :missing
  defp mode(module) when is_atom(module), do: simulated_mode(module)
  defp mode(_), do: :live

  defp simulated_mode(module) do
    label = module_label(module)

    if String.contains?(label, ["Simulated", "Console", "Log", "Offline", "Local", "Heuristic"]) do
      :simulated
    else
      :live
    end
  end

  defp module_label(nil), do: "not configured"
  defp module_label(module) when is_atom(module), do: inspect(module)
  defp module_label(other), do: inspect(other)

  defp decimal(%Decimal{} = value), do: Decimal.round(value, 2)
  defp decimal(value) when is_integer(value), do: Decimal.new(value)
  defp decimal(nil), do: Decimal.new("0.00")

  defp int(%Decimal{} = value), do: Decimal.to_integer(Decimal.round(value, 0))
  defp int(value) when is_integer(value), do: value
  defp int(nil), do: 0

  defp csv_cell(nil), do: ""

  defp csv_cell(value) do
    value = value |> to_string() |> String.replace("\"", "\"\"")

    if String.contains?(value, [",", "\n", "\""]) do
      "\"" <> value <> "\""
    else
      value
    end
  end
end
