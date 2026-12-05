defmodule VirtualStageWeb.DriverLive.CreateTrip do
  @moduledoc """
  Publish a "Virtual Bus Stop". Listing is free; the driver pays the stage fee
  only when accepting a match.

  The AI safe-stage & fuel-split advisor runs asynchronously (`assign_async/3`)
  so route selection never waits on an external provider, and the WhatsApp copy
  generator runs after creation.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Accounts, RouteCatalog, Transit}
  alias VirtualStageWeb.PreviewComponents, as: PC

  @seat_options [
    {"front_left", "Front left"},
    {"rear_right", "Rear right"},
    {"rear_middle", "Rear middle"},
    {"rear_left", "Rear left"}
  ]

  def mount(_params, _session, socket) do
    user = socket.assigns.current_user
    vehicle = Transit.get_vehicle_for(user)
    ready? = Accounts.driver_ready?(user)
    origin = "Ruiru Stage"
    destination = "Afya Centre CBD"
    ai_enabled = VirtualStage.Services.AI.enabled?()

    default_departure =
      DateTime.add(DateTime.utc_now(), 18 * 3600, :second)
      |> DateTime.add(3 * 3600, :second)
      |> Calendar.strftime("%Y-%m-%dT%H:%M")

    {:ok,
     socket
     |> assign(:page_title, "Offer a stage")
     |> assign(:user, user)
     |> assign(:ai_enabled, ai_enabled)
     |> assign(:vehicle, vehicle)
     |> assign(:ready?, ready?)
     |> assign(:seat_options, @seat_options)
     |> assign(:origin, origin)
     |> assign(:destination, destination)
     |> assign(:departure_time, default_departure)
     |> assign(:fuel_share, 150)
     |> assign(:open_seats, ["front_left", "rear_right", "rear_left"])
     |> assign(:women_only, false)
     |> assign(:created_trip, nil)
     |> assign(:share_copy, nil)
     |> assign(:error, nil)
     |> assign(:stages, RouteCatalog.stages())
     |> assign_async(:advice, fn ->
       case advise({origin, destination}, ai_enabled) do
         {:ok, result} -> {:ok, %{advice: result}}
         {:error, reason} -> {:error, reason}
       end
     end)}
  end

  def handle_info(:maybe_advise, socket) do
    {:noreply, socket}
  end

  def handle_event("update_route", params, socket) do
    origin = Map.get(params, "origin", socket.assigns.origin)
    destination = Map.get(params, "destination", socket.assigns.destination)
    ai_enabled = socket.assigns.ai_enabled

    if origin == destination do
      {:noreply, assign(socket, :error, "Origin and destination must be different stages.")}
    else
      socket =
        socket
        |> assign(:origin, origin)
        |> assign(:destination, destination)
        |> assign(:error, nil)
        |> assign_async(:advice, fn ->
          case advise({origin, destination}, ai_enabled) do
            {:ok, result} -> {:ok, %{advice: result}}
            {:error, reason} -> {:error, reason}
          end
        end)

      {:noreply, socket}
    end
  end

  def handle_event("toggle_seat", %{"seat" => seat}, socket) do
    seats =
      if seat in socket.assigns.open_seats do
        List.delete(socket.assigns.open_seats, seat)
      else
        socket.assigns.open_seats ++ [seat]
      end

    {:noreply, assign(socket, :open_seats, seats)}
  end

  def handle_event("toggle_women_only", _params, socket) do
    {:noreply, assign(socket, :women_only, !socket.assigns.women_only)}
  end

  def handle_event("create_trip", params, socket) do
    fuel_share = Map.get(params, "fuel_share", "150")
    departure = Map.get(params, "departure_time", socket.assigns.departure_time)

    attrs = %{
      vehicle_id: socket.assigns.vehicle && socket.assigns.vehicle.id,
      origin_name: socket.assigns.origin,
      origin_point: stage_point(socket.assigns.origin),
      destination_name: socket.assigns.destination,
      destination_point: stage_point(socket.assigns.destination),
      departure_time: parse_departure(departure),
      fuel_share_price_kes: fuel_share,
      open_seat_positions: socket.assigns.open_seats,
      women_only: socket.assigns.women_only
    }

    case Transit.create_trip(socket.assigns.user, attrs) do
      {:ok, trip} ->
        trip = Transit.get_public_trip!(trip.id)

        copy =
          VirtualStage.Services.AI.generate_whatsapp_copy(%{
            origin_name: trip.origin_name,
            destination_name: trip.destination_name,
            departure_time: VirtualStageWeb.ViewModels.time_hhmm(trip.departure_time),
            seats: length(trip.open_seat_positions),
            fuel_share_price_kes: trip.fuel_share_price_kes,
            driver_name: socket.assigns.user.full_name,
            car: "#{trip.vehicle.color} #{trip.vehicle.make_model}",
            vibe_tags: socket.assigns.user.vibe_tags,
            link: url(~p"/trip/#{trip.id}")
          })

        share_copy =
          case copy do
            {:ok, %{"whatsapp_message" => message}} -> message
            _ -> "Seats open on my stage: #{url(~p"/trip/#{trip.id}")}"
          end

        {:noreply,
         socket
         |> assign(:created_trip, trip)
         |> assign(:share_copy, share_copy)
         |> put_flash(:info, "Virtual stage published. Share it with your route.")}

      {:error, :kyc_required} ->
        {:noreply, put_flash(socket, :error, "Verify your identity before listing a stage.")}

      {:error, :pochi_required} ->
        {:noreply,
         put_flash(socket, :error, "Add your Lipa na Pochi number in onboarding first.")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, :error, error_text(changeset))}

      {:error, reason} ->
        {:noreply, assign(socket, :error, "Could not publish the stage: #{inspect(reason)}")}
    end
  end

  def handle_event("goto", %{"screen" => screen}, socket) do
    {:noreply, push_navigate(socket, to: nav_path(screen, socket.assigns.user))}
  end

  defp nav_path("drive", _), do: "/driver"
  defp nav_path("wallet", _), do: "/wallet"

  defp nav_path("ride", user) do
    case Transit.active_ride_for(user) do
      nil -> "/explore"
      booking -> "/rides/#{booking.id}"
    end
  end

  defp nav_path(_, _), do: "/explore"

  defp advise({origin, destination}, ai_enabled) do
    distance = RouteCatalog.distance_km(stage_point(origin), stage_point(destination))

    VirtualStage.Services.AI.suggest_stage_and_fuel(origin, destination, distance,
      enabled: ai_enabled
    )
  end

  defp stage_point(name) do
    name
    |> RouteCatalog.find_stage()
    |> case do
      nil -> RouteCatalog.stages() |> hd() |> RouteCatalog.to_point()
      stage -> RouteCatalog.to_point(stage)
    end
  end

  defp parse_departure(value) do
    case DateTime.from_iso8601(value <> ":00Z") do
      {:ok, datetime, _offset} -> datetime
      _ -> DateTime.add(DateTime.utc_now(), 3600, :second)
    end
  end

  defp error_text(%Ecto.Changeset{} = changeset) do
    changeset.errors
    |> Enum.map(fn {_field, {message, _opts}} -> message end)
    |> Enum.join(", ")
  end

  def render(assigns) do
    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:grid lg:min-h-[calc(100dvh-4rem)] lg:max-w-[1440px] lg:grid-cols-[380px_minmax(0,1fr)] lg:items-start lg:gap-6 lg:bg-transparent lg:p-6">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />
      <div class="rounded-b-[32px] bg-brand-cyan px-6 pt-6 pb-8 text-white shadow-sm lg:sticky lg:top-20 lg:col-start-1 lg:row-span-2 lg:max-h-[calc(100dvh-6rem)] lg:overflow-y-auto lg:rounded-[28px] lg:shadow-lg">
        <div class="mt-4 flex items-start justify-between">
          <div>
            <p class="text-xs font-semibold tracking-[0.16em] text-white/70 uppercase">Driver</p>
            <h1 class="mt-1 font-display text-2xl leading-tight font-extrabold">
              Open a virtual stage
            </h1>
          </div>
          <.link
            navigate="/driver"
            class="rounded-full bg-white/20 px-3 py-2 text-xs font-semibold"
          >
            Dashboard
          </.link>
        </div>
        <p class="mt-2 text-sm text-white/80">
          Listing is free. You pay the KES stage fee only when you accept a match.
        </p>
      </div>

      <div class="-mt-4 flex-1 rounded-t-[32px] bg-white px-6 pt-7 pb-28 lg:col-start-2 lg:row-start-1 lg:mx-auto lg:mt-0 lg:w-full lg:max-w-[860px] lg:rounded-[28px] lg:px-7 lg:pt-7 lg:shadow-lg">
        <div :if={!@ready?} class="rounded-3xl bg-amber-50 p-5 ring-1 ring-amber-200">
          <p class="flex items-center gap-2 font-display text-base font-bold text-amber-800">
            <.icon name="hero-shield-check" class="size-5" /> Driver setup not complete
          </p>
          <p class="mt-1 text-sm text-amber-800/80">
            A verified selfie, a vehicle and a Lipa na Pochi number are required
            before you can publish a stage.
          </p>
          <.link
            navigate="/onboarding"
            class="mt-3 inline-flex min-h-11 items-center rounded-full bg-amber-800 px-4 text-sm font-semibold text-white"
          >
            Complete setup
          </.link>
        </div>

        <div :if={@created_trip} class="space-y-4">
          <div class="rounded-3xl bg-emerald-50 p-5 ring-1 ring-emerald-200">
            <p class="flex items-center gap-2 font-display text-base font-bold text-emerald-700">
              <.icon name="hero-check-badge" class="size-5" /> Stage is live
            </p>
            <p class="mt-1 text-sm text-emerald-800/80">
              {@created_trip.origin_name} → {@created_trip.destination_name} · {VirtualStageWeb.ViewModels.time_hhmm(
                @created_trip.departure_time
              )}
            </p>
          </div>

          <div class="rounded-3xl bg-app-mist p-4 ring-1 ring-slate-100">
            <p class="flex items-center gap-2 text-xs font-semibold tracking-[0.12em] text-brand-cyan-deep uppercase">
              <.icon name="hero-sparkles" class="size-4" /> AI WhatsApp copy
            </p>
            <p class="mt-2 whitespace-pre-line text-sm leading-relaxed text-brand-slate">
              {@share_copy}
            </p>
            <div class="mt-3 flex gap-2">
              <a
                href={"https://wa.me/?text=#{URI.encode_www_form(@share_copy)}"}
                target="_blank"
                rel="noopener"
                class="min-h-11 flex-1 rounded-full bg-emerald-600 py-2.5 text-center text-sm font-semibold text-white"
              >
                Share on WhatsApp
              </a>
              <a
                href={~p"/trip/#{@created_trip.id}"}
                class="min-h-11 flex-1 rounded-full bg-white py-2.5 text-center text-sm font-semibold text-brand-slate ring-1 ring-slate-200"
              >
                Preview
              </a>
            </div>
          </div>

          <.link
            navigate="/driver"
            class="block min-h-12 rounded-full bg-brand-slate py-3 text-center text-sm font-semibold text-white"
          >
            Back to dashboard
          </.link>
        </div>

        <form :if={!@created_trip} id="trip-form" phx-submit="create_trip" class="space-y-4">
          <div id="route-fields" phx-change="update_route">
            <div class="grid grid-cols-2 gap-2">
              <label class="block">
                <span class="mb-1.5 block text-xs font-semibold text-brand-slate">From</span>
                <select
                  name="origin"
                  class="min-h-12 w-full rounded-2xl border border-slate-200 bg-app-mist px-3 text-sm font-semibold text-brand-slate focus:border-brand-cyan focus:ring-0"
                >
                  <option :for={stage <- @stages} value={stage.name} selected={stage.name == @origin}>
                    {stage.name}
                  </option>
                </select>
              </label>
              <label class="block">
                <span class="mb-1.5 block text-xs font-semibold text-brand-slate">To</span>
                <select
                  name="destination"
                  class="min-h-12 w-full rounded-2xl border border-slate-200 bg-app-mist px-3 text-sm font-semibold text-brand-slate focus:border-brand-cyan focus:ring-0"
                >
                  <option
                    :for={stage <- @stages}
                    value={stage.name}
                    selected={stage.name == @destination}
                  >
                    {stage.name}
                  </option>
                </select>
              </label>
            </div>

            <div :if={@advice} class="mt-3 space-y-2">
              <div
                :if={@advice.ok?}
                class="rounded-2xl bg-brand-cyan-soft p-3 text-xs text-brand-slate ring-1 ring-brand-cyan/25"
              >
                <p class="flex items-center gap-1.5 font-semibold text-brand-cyan-deep">
                  <.icon name="hero-sparkles" class="size-3.5" /> AI fuel advisor
                </p>
                <p class="mt-1">
                  Suggested split: KES {@advice.result["recommended_fuel_min_kes"]} – {@advice.result[
                    "recommended_fuel_max_kes"
                  ]} per seat
                </p>
                <div class="mt-2 flex flex-wrap gap-1.5">
                  <span
                    :for={landmark <- @advice.result["safe_landmarks"]}
                    class="rounded-full bg-white px-2 py-1 text-[11px] font-medium text-brand-slate ring-1 ring-brand-cyan/20"
                  >
                    {landmark}
                  </span>
                </div>
              </div>
            </div>
          </div>

          <div class="grid grid-cols-2 gap-3">
            <label class="block">
              <span class="mb-1.5 block text-xs font-semibold text-brand-slate">Departure</span>
              <input
                type="datetime-local"
                name="departure_time"
                value={@departure_time}
                class="min-h-12 w-full rounded-2xl border border-slate-200 bg-app-mist px-3 text-sm font-semibold text-brand-slate focus:border-brand-cyan focus:ring-0"
                required
              />
            </label>
            <label class="block">
              <span class="mb-1.5 block text-xs font-semibold text-brand-slate">Fuel per seat (KES)</span>
              <input
                type="number"
                name="fuel_share"
                value={@fuel_share}
                min="0"
                step="10"
                class="min-h-12 w-full rounded-2xl border border-slate-200 bg-app-mist px-3 text-sm font-semibold text-brand-slate focus:border-brand-cyan focus:ring-0"
                required
              />
            </label>
          </div>

          <div>
            <p class="mb-2 text-xs font-semibold text-brand-slate">Open seat positions (RHD)</p>
            <div class="grid grid-cols-2 gap-2">
              <button
                :for={{value, label} <- @seat_options}
                type="button"
                phx-click="toggle_seat"
                phx-value-seat={value}
                class={[
                  "min-h-12 rounded-2xl px-3 text-sm font-semibold ring-1 transition",
                  if(value in @open_seats,
                    do: "bg-brand-cyan text-white ring-brand-cyan",
                    else: "bg-app-mist text-brand-slate ring-slate-200"
                  )
                ]}
              >
                {label}
              </button>
            </div>
          </div>

          <button
            type="button"
            phx-click="toggle_women_only"
            class={[
              "flex min-h-12 w-full items-center justify-between rounded-2xl px-4 text-sm font-semibold ring-1",
              if(@women_only,
                do: "bg-violet-50 text-violet-700 ring-violet-200",
                else: "bg-app-mist text-brand-slate ring-slate-200"
              )
            ]}
          >
            Women only ride
            <span class="text-xs font-medium">{if @women_only, do: "On", else: "Off"}</span>
          </button>

          <p :if={@error} class="rounded-2xl bg-rose-50 px-3 py-2 text-sm font-medium text-rose-600">
            {@error}
          </p>

          <button
            type="submit"
            phx-disable-with="Publishing…"
            class="min-h-14 w-full rounded-full bg-brand-slate py-4 font-semibold text-white shadow-md transition active:scale-[0.98]"
          >
            Publish virtual stage
          </button>
        </form>
      </div>

      <PC.bottom_nav active={:create} role={@role} />
    </div>
    """
  end
end
