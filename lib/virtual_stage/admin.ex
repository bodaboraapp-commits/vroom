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

  @doc "Latest stages with driver and vehicle preloaded."
  def recent_trips(limit \\ 8) do
    Repo.all(
      from t in Trip,
        order_by: [desc: t.inserted_at],
        limit: ^limit,
        preload: [:driver, :vehicle]
    )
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

  @doc "Riders on the platform."
  def riders(limit \\ 20) do
    Repo.all(
      from u in User,
        where: u.role == :user,
        order_by: [desc: u.inserted_at],
        limit: ^limit
    )
  end

  def vehicle_for(%User{} = user), do: VirtualStage.Transit.get_vehicle_for(user)

  def vehicles(%User{} = user) do
    Repo.all(from v in Vehicle, where: v.driver_id == ^user.id, order_by: [desc: v.inserted_at])
  end

  def trips_for_driver(%User{} = user, limit \\ 5) do
    Repo.all(
      from t in Trip,
        where: t.driver_id == ^user.id,
        order_by: [desc: t.departure_time],
        limit: ^limit
    )
  end

  def bookings_for(%User{} = user, limit \\ 5) do
    Repo.all(
      from b in Booking,
        where: b.traveler_id == ^user.id,
        order_by: [desc: b.inserted_at],
        limit: ^limit,
        preload: [:trip]
    )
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
end
