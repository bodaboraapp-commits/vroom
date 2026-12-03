defmodule VirtualStageWeb.TripLive.PublicPreview do
  @moduledoc """
  WhatsApp-friendly public landing page for a virtual stage (`/trip/:id`).

  OpenGraph tags live in the root layout, so this page renders the same route,
  driver, fare and seats that a crawler would see before login.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Billing, RouteCatalog, Transit}
  alias VirtualStageWeb.PreviewComponents, as: PC

  def mount(%{"id" => trip_id}, _session, socket) do
    case Transit.get_trip(trip_id) do
      nil ->
        {:ok,
         socket
         |> put_flash(:error, "That stage is no longer available.")
         |> push_navigate(to: "/")}

      _trip ->
        trip = Transit.get_public_trip!(trip_id)
        driver = VirtualStageWeb.ViewModels.driver_view(%{driver: trip.driver})

        {:ok,
         socket
         |> assign(:page_title, "#{trip.origin_name} → #{trip.destination_name} stage")
         |> assign(:trip, trip)
         |> assign(:driver, driver)
         |> assign(:vehicle, VirtualStageWeb.ViewModels.vehicle_view(trip.vehicle))
         |> assign(
           :landmarks,
           RouteCatalog.safe_landmarks(trip.origin_name, trip.destination_name)
         )
         |> assign(
           :distance_km,
           Float.round(RouteCatalog.distance_km(trip.origin_point, trip.destination_point), 1)
         )
         |> assign(:stage_fee, Billing.traveler_fee(1))
         |> assign(:share_text, share_text(trip))}
    end
  end

  defp corridor_name(origin, destination) do
    case VirtualStage.RouteCatalog.corridor_key(origin, destination) do
      nil -> "shortest route"
      "ruiru-cbd" -> "Thika Road"
      "juja-cbd" -> "Thika Superhighway"
      "ruaka-westlands" -> "Limuru Road"
      "kikuyu-cbd" -> "Waiyaki Way"
      "karen-cbd" -> "Ngong Road"
      "rongai-cbd" -> "Magadi Road"
      "mlolongo-cbd" -> "Mombasa Road"
      "southb-westlands" -> "Mombasa Road / Westlands"
      _ -> "shortest route"
    end
  end

  defp share_text(trip) do
    "Seats open on my Vroom: #{trip.origin_name} → #{trip.destination_name} at " <>
      "#{VirtualStageWeb.ViewModels.time_hhmm(trip.departure_time)}. " <>
      "#{trip.available_seats} seat(s) at KES #{trip.fuel_share_price_kes} fuel share."
  end

  def render(assigns) do
    ~H"""
    <div class="mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:my-8 lg:min-h-[calc(100dvh-4rem)] lg:max-w-[960px] lg:overflow-hidden lg:rounded-[32px] lg:shadow-2xl">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />
      <div class="rounded-b-[32px] bg-brand-cyan px-6 pt-8 pb-9 text-white shadow-sm">
        <div class="flex items-center justify-between">
          <div class="flex items-center gap-2.5">
            <PC.brand_mark class="size-11 text-brand-cyan-deep" />
            <VirtualStageWeb.BrandComponents.wordmark class="text-lg text-brand-slate" />
          </div>
          <span class="rounded-full bg-white/20 px-3 py-1.5 text-xs font-semibold">
            Shared private stage
          </span>
        </div>

        <h1 class="mt-5 font-display text-2xl leading-tight font-extrabold">
          {@trip.origin_name} → {@trip.destination_name}
        </h1>
        <p class="mt-1.5 text-sm text-white/85">
          {VirtualStageWeb.ViewModels.date_label(@trip.departure_time)} · {VirtualStageWeb.ViewModels.time_hhmm(
            @trip.departure_time
          )} · {if @trip.women_only, do: "Women only", else: "Open to all"}
        </p>

        <div class="mt-4 grid grid-cols-2 gap-2">
          <div class="rounded-2xl bg-white/15 px-3 py-2.5">
            <p class="text-xs text-white/70">Fuel share / seat</p>
            <p class="font-display text-lg font-bold tabular-nums">
              KES {@trip.fuel_share_price_kes}
            </p>
          </div>
          <div class="rounded-2xl bg-white/15 px-3 py-2.5">
            <p class="text-xs text-white/70">Seats open</p>
            <p class="font-display text-lg font-bold tabular-nums">
              {@trip.available_seats} / {@trip.total_seats}
            </p>
          </div>
        </div>
      </div>

      <div class="-mt-4 flex flex-1 flex-col rounded-t-[32px] bg-white px-6 pt-6 pb-8">
        <div class="flex items-center gap-3">
          <PC.avatar initials={@driver.initials} tone={@driver.tone} size="lg" />
          <div>
            <p class="flex items-center gap-1 font-display text-base font-bold text-brand-slate">
              {@driver.name}
              <span :if={@driver.verified} class="text-brand-cyan-deep">
                <.icon name="hero-check-badge" class="size-4" />
              </span>
            </p>
            <PC.rating rating={@driver.rating} rides={@driver.rides} />
          </div>
        </div>

        <p
          :if={@driver.ai_summary}
          class="mt-3 rounded-2xl bg-brand-cyan-soft px-3.5 py-2.5 text-xs leading-relaxed text-brand-slate ring-1 ring-brand-cyan/20"
        >
          <span class="font-semibold text-brand-cyan-deep">AI vibe:</span> {@driver.ai_summary}
        </p>

        <div class="mt-4">
          <PC.route_timeline
            origin={@trip.origin_name}
            destination={@trip.destination_name}
            tone={:on_white}
            meta={"#{@distance_km} km · via #{corridor_name(@trip.origin_name, @trip.destination_name)}"}
          />
        </div>

        <div class="mt-4 grid grid-cols-2 gap-2">
          <div class="rounded-2xl bg-app-mist p-3 ring-1 ring-slate-100">
            <p class="text-xs text-muted">Vehicle</p>
            <p class="text-sm font-semibold text-brand-slate">{@vehicle.make_model}</p>
            <p class="text-xs text-muted">{@vehicle.color} · {@vehicle.plate}</p>
          </div>
          <div class="rounded-2xl bg-app-mist p-3 ring-1 ring-slate-100">
            <p class="text-xs text-muted">Stage fee</p>
            <p class="text-sm font-semibold text-brand-slate">KES {@stage_fee}</p>
            <p class="text-xs text-muted">paid in-platform once</p>
          </div>
        </div>

        <div class="mt-4 rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100">
          <p class="flex items-center gap-2 text-xs font-semibold text-brand-slate">
            <.icon name="hero-map-pin" class="size-4 text-brand-cyan-deep" /> Safe meetup spots
          </p>
          <ul class="mt-2 space-y-1.5">
            <li :for={landmark <- @landmarks} class="flex items-start gap-2 text-xs text-muted">
              <.icon name="hero-check" class="mt-0.5 size-3.5 text-brand-cyan-deep" />
              {landmark}
            </li>
          </ul>
        </div>

        <div class="mt-5 flex flex-col gap-2">
          <a
            href={"/explore?origin=#{URI.encode_www_form(@trip.origin_name)}&destination=#{URI.encode_www_form(@trip.destination_name)}"}
            class="min-h-14 rounded-full bg-brand-slate py-4 text-center font-semibold text-white shadow-md"
          >
            Reserve a seat
          </a>
          <a
            href={"https://wa.me/?text=#{URI.encode_www_form(@share_text)}"}
            target="_blank"
            rel="noopener"
            class="min-h-12 rounded-full bg-emerald-50 py-3 text-center text-sm font-semibold text-emerald-700 ring-1 ring-emerald-200"
          >
            Share on WhatsApp
          </a>
          <a href="/login" class="text-center text-xs font-semibold text-muted">
            Already have an account? Sign in
          </a>
        </div>

        <p class="mt-5 text-center text-[11px] leading-relaxed text-muted">
          Vroom never holds fuel money. Pay the driver directly with Lipa
          na Pochi after the physical meetup and handshake PIN.
        </p>
      </div>
    </div>
    """
  end
end
