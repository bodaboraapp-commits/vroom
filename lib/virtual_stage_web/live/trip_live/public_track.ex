defmodule VirtualStageWeb.TripLive.PublicTrack do
  @moduledoc """
  Public live GPS tracking page for emergency contacts (`/track/:token`).

  The map is rendered server-side as an SVG polyline of the PostGIS route, so it
  works without a Google Maps key and updates through PubSub.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.{RouteCatalog, Transit}
  alias VirtualStageWeb.PreviewComponents, as: PC

  def mount(%{"token" => token}, _session, socket) do
    case Transit.get_booking_by_track_token(token) do
      nil ->
        {:ok,
         socket
         |> put_flash(:error, "That tracking link is not valid.")
         |> push_navigate(to: "/")}

      booking ->
        if connected?(socket) do
          Transit.subscribe_track(booking.trip.id)
        end

        trip = booking.trip
        {lat, lng} = current_position(trip)

        {:ok,
         socket
         |> assign(:page_title, "Live ride tracking")
         |> assign(:booking, booking)
         |> assign(:trip, trip)
         |> assign(:driver, VirtualStageWeb.ViewModels.driver_view(%{driver: trip.driver}))
         |> assign(:lat, lat)
         |> assign(:lng, lng)
         |> assign(:point, svg_point(trip, lat, lng))
         |> assign(:eta_minutes, eta_minutes(trip, lat, lng))
         |> assign(:updated_at, DateTime.utc_now())
         |> assign(:status, status_label(booking.status))
         |> assign(:maps_key, VirtualStage.Integrations.google_maps_api_key())
         |> assign(:route_json, route_json(trip))
         |> assign(:origin_json, point_json(trip.origin_point))
         |> assign(:destination_json, point_json(trip.destination_point))
         |> assign(:current_json, Jason.encode!([lat * 1.0, lng * 1.0]))}
    end
  end

  def handle_event("goto", _params, socket), do: {:noreply, socket}

  def handle_info({:location, lat, lng}, socket) do
    {:noreply,
     socket
     |> assign(:lat, lat)
     |> assign(:lng, lng)
     |> assign(:point, svg_point(socket.assigns.trip, lat, lng))
     |> assign(:updated_at, DateTime.utc_now())
     |> assign(:eta_minutes, eta_minutes(socket.assigns.trip, lat, lng))
     |> assign(:current_json, Jason.encode!([lat * 1.0, lng * 1.0]))
     |> push_event("map:update", %{current: [lat, lng]})}
  end

  defp route_json(trip) do
    trip.route_polyline.coordinates
    |> Enum.map(fn {lng, lat} -> [lat * 1.0, lng * 1.0] end)
    |> Jason.encode!()
  end

  defp point_json(point) do
    {lng, lat} = point.coordinates
    Jason.encode!([lat * 1.0, lng * 1.0])
  end

  defp current_position(%{current_lat: lat, current_lng: lng})
       when is_number(lat) and is_number(lng),
       do: {lat, lng}

  defp current_position(trip) do
    {lng, lat} = trip.origin_point.coordinates
    {lat, lng}
  end

  defp svg_point(trip, lat, lng) do
    {min_lng, max_lng, min_lat, max_lat} = bounds(trip.route_polyline.coordinates)
    project(lng, lat, min_lng, max_lng, min_lat, max_lat)
  end

  defp bounds(coordinates) do
    lngs = Enum.map(coordinates, &elem(&1, 0))
    lats = Enum.map(coordinates, &elem(&1, 1))

    min_lng = Enum.min(lngs)
    max_lng = Enum.max(lngs)
    min_lat = Enum.min(lats)
    max_lat = Enum.max(lats)

    pad_lng = max((max_lng - min_lng) * 0.15, 0.002)
    pad_lat = max((max_lat - min_lat) * 0.15, 0.002)

    {min_lng - pad_lng, max_lng + pad_lng, min_lat - pad_lat, max_lat + pad_lat}
  end

  @doc false
  def project(lng, lat, min_lng, max_lng, min_lat, max_lat) do
    width = 320
    height = 360
    x = (lng - min_lng) / max(max_lng - min_lng, 0.000001) * width
    y = (1 - (lat - min_lat) / max(max_lat - min_lat, 0.000001)) * height
    {x, y}
  end

  defp eta_minutes(trip, lat, lng) do
    point = RouteCatalog.point_from_lat_lng(lat, lng)
    distance = RouteCatalog.distance_km(point, trip.destination_point)
    max(round(distance / 25 * 60), 1)
  end

  defp status_label(:accepted), do: "Meetup at the stage"
  defp status_label(:in_transit), do: "On the road"
  defp status_label(:completed), do: "Arrived"
  defp status_label(:declined), do: "Ride cancelled"
  defp status_label(other), do: to_string(other)

  def render(assigns) do
    ~H"""
    <div class="mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:my-8 lg:min-h-[calc(100dvh-4rem)] lg:max-w-[960px] lg:overflow-hidden lg:rounded-[32px] lg:shadow-2xl">
      <div class="rounded-b-[32px] bg-brand-cyan px-6 pt-8 pb-9 text-white shadow-sm">
        <div class="flex items-center justify-between">
          <PC.brand_mark class="size-11 text-brand-cyan-deep" />
          <span class="rounded-full bg-white/20 px-3 py-1.5 text-xs font-semibold">
            Live tracking
          </span>
        </div>
        <h1 class="mt-5 font-display text-2xl font-extrabold">
          {@booking.traveler.full_name}'s ride
        </h1>
        <p class="mt-1 text-sm text-white/85">
          {@trip.origin_name} → {@trip.destination_name} · {@status}
        </p>
      </div>

      <div class="-mt-4 flex flex-1 flex-col rounded-t-[32px] bg-white px-6 pt-6 pb-8">
        <div class="relative overflow-hidden rounded-3xl bg-[#E8EEF5] ring-1 ring-slate-200">
          <div
            :if={@maps_key}
            id="google-track-map"
            phx-hook="GoogleMap"
            phx-update="ignore"
            class="h-72 w-full"
            data-route={@route_json}
            data-origin={@origin_json}
            data-destination={@destination_json}
            data-current={@current_json}
            data-zoom="14"
          >
            <div
              data-google-map-fallback
              class="hidden h-72 w-full items-center justify-center text-xs font-semibold text-slate-500"
            >
              Route map unavailable - check the Google Maps key in admin.
            </div>
          </div>

          <svg
            :if={!@maps_key}
            viewBox="0 0 320 360"
            class="h-72 w-full"
            aria-label="Route map"
          >
            <defs>
              <linearGradient id="track-bg" x1="0" y1="0" x2="0" y2="1">
                <stop stop-color="#F0F9FC" />
                <stop offset="1" stop-color="#E2E8F0" />
              </linearGradient>
            </defs>
            <rect width="320" height="360" fill="url(#track-bg)" />

            <path
              d="M0 80 H320 M0 160 H320 M0 240 H320 M0 320 H320"
              stroke="#CBD5E1"
              stroke-width="1"
              opacity="0.35"
            />
            <path
              d="M80 0 V360 M160 0 V360 M240 0 V360"
              stroke="#CBD5E1"
              stroke-width="1"
              opacity="0.35"
            />

            <polyline
              points={polyline_points(@trip.route_polyline.coordinates)}
              fill="none"
              stroke="#0284C7"
              stroke-width="10"
              stroke-linecap="round"
              stroke-linejoin="round"
              opacity="0.35"
            />
            <polyline
              points={polyline_points(@trip.route_polyline.coordinates)}
              fill="none"
              stroke="#3E4C5E"
              stroke-width="4"
              stroke-dasharray="10 8"
              stroke-linecap="round"
            />

            <circle cx={elem(@point, 0)} cy={elem(@point, 1)} r="14" fill="#0284C7" opacity="0.35" />
            <circle
              cx={elem(@point, 0)}
              cy={elem(@point, 1)}
              r="7"
              fill="#3E4C5E"
              stroke="#fff"
              stroke-width="3"
            />
          </svg>

          <div class="absolute top-3 left-3 rounded-full bg-white/90 px-3 py-1.5 text-[11px] font-semibold text-brand-slate shadow-sm">
            Updated {Calendar.strftime(@updated_at, "%H:%M:%S")} UTC
          </div>
          <div class="absolute right-3 bottom-3 rounded-2xl bg-callout-navy px-3 py-2 text-white shadow-lg">
            <p class="text-[10px] tracking-[0.14em] text-white/60 uppercase">ETA</p>
            <p class="font-display text-lg font-bold tabular-nums">{@eta_minutes} min</p>
          </div>
        </div>

        <div class="mt-4 flex items-center gap-3 rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100">
          <PC.avatar initials={@driver.initials} tone={@driver.tone} />
          <div class="flex-1">
            <p class="text-sm font-semibold text-brand-slate">{@driver.name}</p>
            <p class="text-xs text-muted">
              Your driver · {if @driver.verified, do: "Verified", else: "Unverified"}
            </p>
          </div>
          <span class="rounded-full bg-white px-2.5 py-1 text-xs font-semibold text-brand-slate ring-1 ring-slate-200">
            {current_coords(@lat, @lng)}
          </span>
        </div>

        <div class="mt-3 rounded-2xl bg-app-mist p-4 text-xs leading-relaxed text-muted ring-1 ring-slate-100">
          Share this link with a family member so they can follow the ride. The
          stream stops updating when the ride completes, and the link only shows
          the traveler's name and route.
        </div>

        <p class="mt-4 text-center text-[11px] text-muted">
          Vroom · live GPS through the driver's browser
        </p>
      </div>
    </div>
    """
  end

  defp polyline_points(coordinates) do
    {min_lng, max_lng, min_lat, max_lat} = bounds(coordinates)

    Enum.map_join(coordinates, " ", fn {lng, lat} ->
      {x, y} = project(lng, lat, min_lng, max_lng, min_lat, max_lat)
      "#{Float.round(x, 1)},#{Float.round(y, 1)}"
    end)
  end

  defp current_coords(lat, lng) do
    "#{Float.round(lat * 1.0, 4)}, #{Float.round(lng * 1.0, 4)}"
  end
end
