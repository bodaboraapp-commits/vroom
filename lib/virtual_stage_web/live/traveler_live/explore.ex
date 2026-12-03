defmodule VirtualStageWeb.TravelerLive.Explore do
  @moduledoc """
  Traveler discovery: route + date + passengers search (including a natural
  language query), the verified-driver swipe deck and the seat checkout.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Billing, RouteCatalog, Transit}
  alias VirtualStageWeb.PreviewComponents, as: PC
  alias VirtualStageWeb.TravelerLive.SeatSelectorComponent

  def mount(params, _session, socket) do
    user = socket.assigns.current_user
    origin = resolve_stage(params["origin"], "Ruiru Stage")
    destination = resolve_stage(params["destination"], "Afya Centre CBD")

    {:ok,
     socket
     |> assign(:page_title, "Find your stage")
     |> assign(:user, user)
     |> assign(:stages, RouteCatalog.stages())
     |> assign(:origin, origin)
     |> assign(:destination, destination)
     |> assign(:date_mode, :tomorrow)
     |> assign(:pick_date, Date.add(Date.utc_today(), 1) |> Date.to_iso8601())
     |> assign(:passengers, 1)
     |> assign(:women_only, false)
     |> assign(:vibe_filter, [])
     |> assign(:ai_query, "")
     |> assign(:ai_hint, nil)
     |> assign(:matches, [])
     |> assign(:cards, [])
     |> assign(:deck_index, 0)
     |> assign(:selected_trip, nil)
     |> assign(:selected_seats, [])
     |> assign(:seat_error, nil)
     |> assign(:topup, nil)
     |> assign(:loading, false)
     |> search()}
  end

  def handle_event("set_date", %{"date" => value}, socket) do
    mode =
      case value do
        "today" -> :today
        "pick" -> :pick
        _ -> :tomorrow
      end

    {:noreply, socket |> assign(:date_mode, mode) |> search()}
  end

  def handle_event("set_passengers", %{"count" => count}, socket) do
    passengers = count |> String.to_integer() |> min(4) |> max(1)
    {:noreply, socket |> assign(:passengers, passengers) |> search()}
  end

  def handle_event("toggle_women_only", _params, socket) do
    {:noreply, socket |> assign(:women_only, !socket.assigns.women_only) |> search()}
  end

  def handle_event("toggle_vibe", %{"vibe" => vibe}, socket) do
    vibes =
      if vibe in socket.assigns.vibe_filter do
        List.delete(socket.assigns.vibe_filter, vibe)
      else
        socket.assigns.vibe_filter ++ [vibe]
      end

    {:noreply, socket |> assign(:vibe_filter, vibes) |> search()}
  end

  def handle_event("search", params, socket) do
    socket =
      socket
      |> assign(:origin, Map.get(params, "origin", socket.assigns.origin))
      |> assign(:destination, Map.get(params, "destination", socket.assigns.destination))
      |> assign(:pick_date, Map.get(params, "pick_date", socket.assigns.pick_date))

    {:noreply, search(socket)}
  end

  def handle_event("swap_route", _params, socket) do
    {:noreply,
     socket
     |> assign(:origin, socket.assigns.destination)
     |> assign(:destination, socket.assigns.origin)
     |> search()}
  end

  def handle_event("ai_search", %{"query" => query}, socket) do
    socket = assign(socket, :ai_query, query)

    case VirtualStage.Services.AI.parse_commute_query(query) do
      {:ok, parsed} ->
        origin = parsed["origin_query"] || socket.assigns.origin
        destination = parsed["destination_query"] || socket.assigns.destination

        origin = resolve_stage(origin, socket.assigns.origin)
        destination = resolve_stage(destination, socket.assigns.destination)

        date_mode =
          case parsed["date_offset_days"] do
            1 -> :tomorrow
            0 -> :today
            _ -> socket.assigns.date_mode
          end

        passengers = parsed["seats_needed"] || socket.assigns.passengers
        hint = parsed["time_window"]

        socket
        |> assign(:origin, origin)
        |> assign(:destination, destination)
        |> assign(:date_mode, date_mode)
        |> assign(:passengers, passengers |> min(4) |> max(1))
        |> assign(:women_only, socket.assigns.women_only || parsed["women_only"] == true)
        |> assign(:ai_hint, hint)
        |> search()
        |> then(&{:noreply, &1})

      _ ->
        {:noreply, put_flash(socket, :error, "AI could not read that search. Try the filters.")}
    end
  end

  def handle_event("pass", _params, socket) do
    {:noreply, next_card(socket)}
  end

  def handle_event("match", _params, socket) do
    case Enum.at(socket.assigns.matches, socket.assigns.deck_index) do
      nil ->
        {:noreply, put_flash(socket, :info, "No more stages in this deck. Widen your search.")}

      trip ->
        {:noreply,
         socket
         |> assign(:selected_trip, selected_trip_view(trip, socket.assigns))
         |> assign(:selected_seats, [])
         |> assign(:seat_error, nil)}
    end
  end

  def handle_event("close_seat_selector", _params, socket) do
    {:noreply, socket |> assign(:selected_trip, nil) |> assign(:selected_seats, [])}
  end

  def handle_event("select_seat", %{"seat" => seat}, socket) do
    trip = socket.assigns.selected_trip

    selected =
      cond do
        seat in trip.booked_seats ->
          socket.assigns.selected_seats

        seat in socket.assigns.selected_seats ->
          List.delete(socket.assigns.selected_seats, seat)

        length(socket.assigns.selected_seats) >= 4 ->
          socket.assigns.selected_seats

        true ->
          socket.assigns.selected_seats ++ [seat]
      end

    {:noreply, socket |> assign(:selected_seats, selected) |> assign(:seat_error, nil)}
  end

  def handle_event("any_seat", _params, socket) do
    trip = socket.assigns.selected_trip
    open = Enum.reject(trip.open_seats, &(&1 in trip.booked_seats))
    seat = List.first(open)
    selected = if seat, do: [seat], else: []
    {:noreply, assign(socket, :selected_seats, selected)}
  end

  def handle_event("confirm_seats", _params, socket) do
    trip = socket.assigns.selected_trip
    user = socket.assigns.user
    seats = socket.assigns.selected_seats

    if seats == [] do
      {:noreply, assign(socket, :seat_error, "Pick at least one seat.")}
    else
      params = %{
        selected_seats: seats,
        pickup_point: socket.assigns.pickup_point,
        dropoff_point: socket.assigns.dropoff_point,
        payment: :auto
      }

      case Transit.request_booking(user, trip.id, params) do
        {:ok, {:pending_driver, booking}} ->
          {:noreply, push_navigate(socket, to: "/rides/#{booking.id}")}

        {:ok, {:awaiting_payment, booking, _checkout}} ->
          {:noreply, push_navigate(socket, to: "/rides/#{booking.id}")}

        {:error, {:insufficient_funds, fee, balance, :traveler}} ->
          {:noreply,
           socket
           |> assign(:seat_error, nil)
           |> assign(:topup, %{fee: fee, balance: balance, shortfall: Decimal.sub(fee, balance)})}

        {:error, :seat_taken} ->
          {:noreply,
           socket
           |> assign(:seat_error, "That seat was just taken. Pick another.")
           |> assign(:selected_trip, reload_selected_trip(socket, trip.id))
           |> assign(:selected_seats, [])}

        {:error, :already_booked} ->
          {:noreply,
           put_flash(socket, :error, "You already have an active booking on this stage.")}

        {:error, _reason} ->
          {:noreply, assign(socket, :seat_error, "Could not book that seat. Try again.")}
      end
    end
  end

  def handle_event("topup", _params, socket) do
    case Billing.create_topup(socket.assigns.user, socket.assigns.topup.shortfall) do
      {:ok, checkout} ->
        {:noreply,
         socket
         |> assign(:topup, Map.put(socket.assigns.topup, :checkout, checkout))
         |> put_flash(:info, "STK push sent. Enter your M-Pesa PIN to complete.")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not start the M-Pesa top up.")}
    end
  end

  def handle_event("simulate_mpesa", _params, socket) do
    checkout = socket.assigns.topup[:checkout]

    if checkout do
      case Billing.simulate_checkout(checkout.checkout_request_id) do
        {:ok, _} ->
          {:noreply,
           socket
           |> assign(:topup, nil)
           |> put_flash(
             :info,
             "Payment received. Your wallet is topped up — confirm the seat again."
           )}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "Payment confirmation failed.")}
      end
    else
      {:noreply, socket}
    end
  end

  def handle_event("notify_me", _params, socket) do
    desired = desired_datetime(socket)

    case Transit.create_route_alert(socket.assigns.user, %{
           origin_name: socket.assigns.origin,
           origin_point: stage_point(socket.assigns.origin),
           destination_name: socket.assigns.destination,
           destination_point: stage_point(socket.assigns.destination),
           desired_time: desired
         }) do
      {:ok, _alert} ->
        {:noreply,
         put_flash(socket, :info, "Saved. We will ping you when a driver opens this stage.")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not save your alert.")}
    end
  end

  def handle_event("goto", %{"screen" => screen}, socket) do
    {:noreply, push_navigate(socket, to: nav_path(screen, socket.assigns.user))}
  end

  defp nav_path("explore", _), do: "/explore"
  defp nav_path("home", _), do: "/explore"

  defp nav_path("ride", user) do
    case Transit.active_ride_for(user) do
      nil -> "/explore"
      booking -> "/rides/#{booking.id}"
    end
  end

  defp nav_path("drive", _), do: "/driver"
  defp nav_path("wallet", _), do: "/wallet"
  defp nav_path(_, _), do: "/explore"

  defp search(socket) do
    date = selected_date(socket.assigns)
    pickup = stage_point(socket.assigns.origin)
    dropoff = stage_point(socket.assigns.destination)

    matches =
      Transit.match_trips(%{
        pickup: pickup,
        dropoff: dropoff,
        date: date,
        seats_needed: socket.assigns.passengers,
        women_only: socket.assigns.women_only,
        traveler: socket.assigns.user,
        vibe_tags: socket.assigns.vibe_filter
      })

    cards =
      Enum.map(matches, fn trip ->
        view =
          VirtualStageWeb.ViewModels.trip_card(trip, %{
            pickup_name: socket.assigns.origin,
            dropoff_name: socket.assigns.destination,
            seats_needed: socket.assigns.passengers,
            women_only: socket.assigns.women_only
          })

        Map.merge(view, %{
          open_seats: trip.open_seat_positions,
          booked_seats: MapSet.to_list(Transit.seats_state(trip).booked),
          raw_trip: trip
        })
      end)

    socket
    |> assign(:matches, matches)
    |> assign(:cards, cards)
    |> assign(:deck_index, 0)
    |> assign(:pickup_point, pickup)
    |> assign(:dropoff_point, dropoff)
    |> assign(:loading, false)
  end

  defp selected_date(%{date_mode: :today}), do: Date.utc_today()
  defp selected_date(%{date_mode: :tomorrow}), do: Date.add(Date.utc_today(), 1)

  defp selected_date(%{pick_date: pick_date}) do
    case Date.from_iso8601(pick_date) do
      {:ok, date} -> date
      _ -> Date.add(Date.utc_today(), 1)
    end
  end

  defp desired_datetime(socket) do
    date = selected_date(socket.assigns)
    DateTime.new!(date, ~T[06:00:00], "Etc/UTC")
  end

  defp stage_point(name) do
    name
    |> RouteCatalog.find_stage()
    |> case do
      nil -> RouteCatalog.stages() |> hd() |> RouteCatalog.to_point()
      stage -> RouteCatalog.to_point(stage)
    end
  end

  defp resolve_stage(nil, fallback), do: fallback

  defp resolve_stage(name, fallback) do
    case RouteCatalog.find_stage(name) do
      nil -> fallback
      stage -> stage.name
    end
  end

  defp selected_trip_view(%VirtualStage.Transit.Trip{} = trip, assigns) do
    view =
      VirtualStageWeb.ViewModels.trip_card(trip, %{
        pickup_name: assigns.origin,
        dropoff_name: assigns.destination
      })

    %{
      id: trip.id,
      layout: view.layout,
      driver: view.driver,
      open_seats: trip.open_seat_positions,
      booked_seats: MapSet.to_list(Transit.seats_state(trip).booked),
      fuel_share: Decimal.to_integer(trip.fuel_share_price_kes),
      stage_fee: Decimal.to_integer(Billing.traveler_fee(1)),
      origin: view.origin,
      destination: view.destination,
      pickup_name: assigns.origin,
      dropoff_name: assigns.destination
    }
  end

  defp reload_selected_trip(socket, trip_id) do
    case Transit.get_trip(trip_id) do
      nil ->
        socket.assigns.selected_trip

      trip ->
        view =
          VirtualStageWeb.ViewModels.trip_card(Transit.get_trip!(trip_id), %{
            pickup_name: socket.assigns.origin,
            dropoff_name: socket.assigns.destination,
            seats_needed: socket.assigns.passengers
          })

        %{
          id: view.id,
          layout: view.layout,
          driver: view.driver,
          open_seats: trip.open_seat_positions,
          booked_seats: MapSet.to_list(Transit.seats_state(trip).booked),
          fuel_share: Decimal.to_integer(trip.fuel_share_price_kes),
          stage_fee: Decimal.to_integer(Billing.traveler_fee(1)),
          origin: view.origin,
          destination: view.destination,
          pickup_name: socket.assigns.origin,
          dropoff_name: socket.assigns.destination
        }
    end
  end

  defp next_card(socket) do
    next = socket.assigns.deck_index + 1

    if next >= length(socket.assigns.cards) do
      socket
      |> assign(:deck_index, next)
      |> put_flash(:info, "That is the whole deck. Try another date or route.")
    else
      assign(socket, :deck_index, next)
    end
  end

  def render(assigns) do
    assigns = assign(assigns, :current_card, Enum.at(assigns.cards, assigns.deck_index))
    assigns = assign(assigns, :next_card, Enum.at(assigns.cards, assigns.deck_index + 1))

    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:grid lg:min-h-[calc(100dvh-4rem)] lg:max-w-[1440px] lg:grid-cols-[400px_minmax(0,1fr)] lg:items-start lg:gap-6 lg:bg-transparent lg:p-6">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />
      <div class="rounded-b-[32px] bg-brand-cyan px-6 pt-6 pb-8 text-white shadow-sm lg:sticky lg:top-20 lg:col-start-1 lg:row-span-2 lg:max-h-[calc(100dvh-6rem)] lg:overflow-y-auto lg:rounded-[28px] lg:shadow-lg">
        <PC.status_bar />

        <div class="mt-4 flex items-start justify-between gap-3">
          <div>
            <p class="text-xs font-semibold tracking-[0.16em] text-white/70 uppercase">
              Karibu, {first_name(@user.full_name)}
            </p>
            <h1 class="mt-1 font-display text-2xl leading-tight font-extrabold">
              Where are we going today?
            </h1>
          </div>
          <a
            href="/settings"
            class="grid size-11 shrink-0 place-items-center rounded-full bg-white/20 text-white"
            aria-label="Settings"
          >
            <.icon name="hero-user-circle" class="size-6" />
          </a>
        </div>

        <form id="search-form" phx-change="search" phx-submit="search" class="mt-5 space-y-3">
          <PC.route_timeline
            origin={@origin}
            destination={@destination}
            tone={:on_cyan}
            swap
          />

          <input
            :if={@date_mode == :pick}
            type="date"
            name="pick_date"
            value={@pick_date}
            min={Date.to_iso8601(Date.utc_today())}
            class="min-h-11 w-full rounded-2xl border-0 bg-white/15 px-3 text-sm font-semibold text-white"
          />

          <div class="grid grid-cols-2 gap-2">
            <select
              name="origin"
              class="min-h-11 rounded-2xl border-0 bg-white/15 px-3 text-sm font-semibold text-white [&>option]:text-brand-slate"
            >
              <option :for={stage <- @stages} value={stage.name} selected={stage.name == @origin}>
                {stage.name}
              </option>
            </select>
            <select
              name="destination"
              class="min-h-11 rounded-2xl border-0 bg-white/15 px-3 text-sm font-semibold text-white [&>option]:text-brand-slate"
            >
              <option :for={stage <- @stages} value={stage.name} selected={stage.name == @destination}>
                {stage.name}
              </option>
            </select>
          </div>
        </form>

        <div class="mt-3 flex items-center gap-2">
          <PC.date_tabs date={@date_mode} />
          <div class="ml-auto flex items-center gap-2">
            <button
              type="button"
              phx-click="toggle_women_only"
              class={[
                "min-h-11 rounded-full px-3 text-xs font-semibold ring-1 transition",
                (@women_only && "bg-white text-brand-slate ring-white") ||
                  "bg-white/15 text-white ring-white/20"
              ]}
            >
              Women only
            </button>
            <div class="rounded-full bg-white/15 px-2 py-1">
              <PC.passenger_picker passengers={@passengers} />
            </div>
          </div>
        </div>

        <form id="ai-search-form" phx-submit="ai_search" class="mt-3 flex gap-2">
          <input
            type="text"
            name="query"
            value={@ai_query}
            placeholder="Try: women-only ride from Kahawa Wendani to Westlands tomorrow 7:30"
            class="min-h-11 w-full rounded-2xl border-0 bg-white/15 px-3 text-sm text-white placeholder:text-white/60 focus:ring-white/40"
          />
          <button
            type="submit"
            class="grid size-11 shrink-0 place-items-center rounded-2xl bg-white text-brand-cyan-deep"
            aria-label="AI search"
          >
            <.icon name="hero-sparkles" class="size-5" />
          </button>
        </form>

        <p :if={@ai_hint} class="mt-2 text-xs text-white/80">
          AI parsed your request · around {@ai_hint}
        </p>
      </div>

      <div class="-mt-3 flex-1 px-4 pt-6 lg:col-start-2 lg:row-start-1 lg:mx-auto lg:mt-0 lg:w-full lg:max-w-[760px] lg:px-0 lg:pt-0">
        <div class="mb-3 flex items-center justify-between px-1">
          <p class="text-xs font-semibold text-brand-slate">
            {length(@cards)} verified stage{if length(@cards) == 1, do: "", else: "s"} on this route
          </p>
          <span class="text-xs text-muted">{length(@vibe_filter)} vibe filters</span>
        </div>

        <div :if={@current_card == nil} class="mt-6">
          <PC.empty_state
            title="No stages open right now"
            copy="Drivers have not listed this route yet. Save the route and we will alert you the moment a seat opens."
          >
            <:actions>
              <button
                type="button"
                phx-click="notify_me"
                class="min-h-12 rounded-full bg-brand-slate px-5 text-sm font-semibold text-white"
              >
                Notify me
              </button>
            </:actions>
          </PC.empty_state>
        </div>

        <div :if={@current_card} class="relative">
          <PC.trip_card
            :if={@next_card}
            trip={@next_card}
            position={:next}
            index={@deck_index + 1}
            total={length(@cards)}
          />

          <PC.trip_card
            trip={@current_card}
            position={:top}
            index={@deck_index}
            total={length(@cards)}
          />

          <div class="mt-5">
            <PC.deck_actions index={@deck_index} total={length(@cards)} />
          </div>
        </div>

        <div class="mt-6 grid grid-cols-2 gap-2">
          <.link
            navigate="/driver/create"
            class="flex min-h-12 items-center justify-center gap-2 rounded-2xl bg-white text-sm font-semibold text-brand-slate ring-1 ring-slate-200"
          >
            <.icon name="hero-plus" class="size-4" /> Offer a stage
          </.link>
          <a
            href="/wallet"
            class="flex min-h-12 items-center justify-center gap-2 rounded-2xl bg-white text-sm font-semibold text-brand-slate ring-1 ring-slate-200"
          >
            <.icon name="hero-wallet" class="size-4" /> Wallet
          </a>
        </div>

        <div class="mt-4 rounded-3xl bg-white p-4 ring-1 ring-slate-100">
          <p class="flex items-center gap-2 text-xs font-semibold text-brand-slate">
            <.icon name="hero-shield-check" class="size-4 text-brand-cyan-deep" /> How matching works
          </p>
          <p class="mt-1 text-xs leading-relaxed text-muted">
            Swipe right to pick a seat. Your stage fee is held as platform credit,
            and you only pay the driver's fuel share directly at the stage after
            the 4 digit handshake PIN is verified.
          </p>
        </div>
      </div>

      <div :if={@selected_trip} class="relative z-40 lg:col-span-2">
        <SeatSelectorComponent.seat_selector
          trip={@selected_trip}
          selected={@selected_seats}
          traveler={VirtualStageWeb.ViewModels.avatar_view(@user)}
          stage_fee={@selected_trip.stage_fee}
          fuel_share={@selected_trip.fuel_share}
          error={@seat_error}
        />
      </div>

      <div
        :if={@topup}
        class="fixed inset-0 z-50 flex items-end justify-center bg-slate-900/50 px-0 sm:px-4"
      >
        <div class="w-full max-w-[430px] rounded-t-[32px] bg-white px-5 pt-5 pb-8 shadow-2xl">
          <h2 class="font-display text-xl font-bold text-brand-slate">Top up to join this stage</h2>
          <p class="mt-1 text-sm text-muted">
            Your wallet is short by <span class="font-semibold text-brand-slate">{@topup.shortfall} KES</span>.
            Pay the stage fee with M-Pesa to confirm the seat.
          </p>

          <div :if={!@topup[:checkout]} class="mt-4">
            <button
              type="button"
              phx-click="topup"
              phx-disable-with="Sending STK push…"
              class="min-h-12 w-full rounded-full bg-brand-cyan py-3 text-sm font-bold text-white"
            >
              Send M-Pesa STK push
            </button>
          </div>

          <div :if={@topup[:checkout]} class="mt-4 space-y-2">
            <div class="rounded-2xl bg-app-mist p-3 text-xs text-muted">
              STK push sent to {@user.phone_number}. In development use the
              simulator button below (production uses the Daraja callback).
            </div>
            <button
              type="button"
              phx-click="simulate_mpesa"
              class="min-h-12 w-full rounded-full bg-brand-slate py-3 text-sm font-semibold text-white"
            >
              Simulate M-Pesa confirmation
            </button>
          </div>

          <button
            type="button"
            phx-click="close_seat_selector"
            class="mt-3 min-h-11 w-full rounded-full text-sm font-semibold text-brand-slate ring-1 ring-slate-200"
          >
            Not now
          </button>
        </div>
      </div>

      <PC.bottom_nav active={:explore} role={@role} />
    </div>
    """
  end

  defp first_name(nil), do: "commuter"
  defp first_name(name), do: name |> String.split() |> List.first()

  @doc false
  def ai_search(assigns), do: assigns
end
