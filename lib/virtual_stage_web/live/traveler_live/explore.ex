defmodule VirtualStageWeb.TravelerLive.Explore do
  @moduledoc """
  Traveler discovery: route + date + passengers search (including a natural
  language query), the verified-driver swipe deck and the seat checkout.
  """

  use VirtualStageWeb, :live_view

  require Logger

  alias VirtualStage.{Accounts, Billing, Integrations, RouteCatalog, Transit}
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
     |> assign(:ai_parsed, nil)
     |> assign(:matches, [])
     |> assign(:cards, [])
     |> assign(:deck_index, 0)
     |> assign(:selected_trip, nil)
     |> assign(:selected_seats, [])
     |> assign(:seat_error, nil)
     |> assign(:payment, nil)
     |> assign(:topup, nil)
     |> assign(:payments_live?, Integrations.payment_configured?())
     |> assign(
       :payments_available?,
       Integrations.payment_configured?() or
         Application.get_env(:virtual_stage, :environment) == :test
     )
     |> assign(:show_help, false)
     |> assign(:search_options_open, false)
     |> assign(:custom_seats_open, false)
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

    {:noreply,
     socket
     |> assign(:passengers, passengers)
     |> assign(:search_options_open, false)
     |> assign(:custom_seats_open, false)
     |> search()}
  end

  def handle_event("open_custom_seats", _params, socket) do
    {:noreply, assign(socket, :custom_seats_open, true)}
  end

  def handle_event("set_custom_passengers", %{"passengers" => value}, socket) do
    passengers = value |> String.to_integer() |> min(4) |> max(4)

    {:noreply,
     socket
     |> assign(:passengers, passengers)
     |> assign(:search_options_open, false)
     |> assign(:custom_seats_open, false)
     |> search()}
  end

  def handle_event("toggle_search_options", _params, socket) do
    {:noreply, assign(socket, :search_options_open, !socket.assigns.search_options_open)}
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
    {:noreply, apply_ai_query(socket, query)}
  end

  def handle_event("use_ai_example", _params, socket) do
    query =
      ai_example(
        socket.assigns.origin,
        socket.assigns.destination,
        socket.assigns.passengers,
        socket.assigns.date_mode
      )

    {:noreply, socket |> assign(:ai_query, query) |> apply_ai_query(query)}
  end

  def handle_event("clear_ai", _params, socket) do
    {:noreply,
     socket
     |> assign(:ai_query, "")
     |> assign(:ai_hint, nil)
     |> assign(:ai_parsed, nil)}
  end

  def handle_event("pass", _params, socket) do
    {:noreply, next_card(socket)}
  end

  def handle_event("match", _params, socket) do
    case Enum.at(socket.assigns.matches, socket.assigns.deck_index) do
      nil ->
        {:noreply, put_flash(socket, :info, "No more stages in this deck. Widen your search.")}

      trip ->
        # The card is thrown off the deck in the UI, so consume it here too.
        # Closing the seat picker reveals the next page instead of the old card.
        next_index = min(socket.assigns.deck_index + 1, length(socket.assigns.matches))

        {:noreply,
         socket
         |> assign(:selected_trip, selected_trip_view(trip, socket.assigns))
         |> assign(:selected_seats, [])
         |> assign(:seat_error, nil)
         |> assign(:deck_index, next_index)}
    end
  end

  def handle_event("close_seat_selector", _params, socket) do
    {:noreply, socket |> assign(:selected_trip, nil) |> assign(:selected_seats, [])}
  end

  def handle_event("open_help", _params, socket), do: {:noreply, assign(socket, :show_help, true)}

  def handle_event("close_help", _params, socket),
    do: {:noreply, assign(socket, :show_help, false)}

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

  def handle_event("confirm_seats", _params, socket) do
    trip = socket.assigns.selected_trip
    seats = socket.assigns.selected_seats
    user = socket.assigns.user

    if seats == [] do
      {:noreply, assign(socket, :seat_error, "Pick at least one seat.")}
    else
      fee = Billing.traveler_fee(length(seats))
      # M-Pesa is the preferred rail when this deployment can complete it;
      # otherwise fall back to a method that actually works now.
      method =
        cond do
          socket.assigns.payments_available? -> :mpesa
          user.free_traveler_credits > 0 -> :free_credit
          true -> :wallet
        end

      {:noreply,
       assign(socket, :payment, %{
         trip_id: trip.id,
         seats: seats,
         fee: fee,
         balance: user.wallet_balance_kes,
         credits: user.free_traveler_credits,
         phone: user.saved_mpesa_phone || user.phone_number,
         wallet_covers: Decimal.compare(user.wallet_balance_kes, fee) != :lt,
         method: method,
         recommended: method,
         error: nil
       })}
    end
  end

  def handle_event("close_payment", _params, socket) do
    {:noreply, assign(socket, :payment, nil)}
  end

  def handle_event("select_payment_method", %{"method" => method}, socket) do
    case socket.assigns.payment do
      nil ->
        {:noreply, socket}

      payment ->
        method =
          case method do
            "free_credit" -> :free_credit
            "wallet" -> :wallet
            "mpesa" -> :mpesa
            _ -> payment.method
          end

        {:noreply, assign(socket, :payment, %{payment | method: method, error: nil})}
    end
  end

  def handle_event("payment_phone", %{"mpesa_phone" => phone}, socket) do
    case socket.assigns.payment do
      nil ->
        {:noreply, socket}

      payment ->
        {:noreply, assign(socket, :payment, %{payment | phone: phone, error: nil})}
    end
  end

  def handle_event("payment_phone", %{"value" => phone}, socket)
      when is_binary(phone) do
    case socket.assigns.payment do
      nil ->
        {:noreply, socket}

      payment ->
        {:noreply, assign(socket, :payment, %{payment | phone: phone, error: nil})}
    end
  end

  def handle_event("pay_stage_fee", %{"source" => source}, socket) do
    payment = socket.assigns.payment

    if is_nil(payment) do
      {:noreply, socket}
    else
      source =
        case source do
          "free_credit" -> :free_credit
          "wallet" -> :wallet
          "mpesa" -> :mpesa
          _ -> :auto
        end

      # Default to the traveler's line, but let them edit the payer number.
      phone = Accounts.normalize_phone(payment.phone || socket.assigns.user.phone_number)

      if source == :mpesa and Accounts.valid_phone?(phone) do
        _ = Accounts.save_mpesa_phone(socket.assigns.user, phone)
      end

      params = %{
        selected_seats: payment.seats,
        pickup_point: socket.assigns.pickup_point,
        dropoff_point: socket.assigns.dropoff_point,
        payment: source,
        payment_phone: phone
      }

      cond do
        source == :mpesa and not socket.assigns.payments_available? ->
          {:noreply,
           assign(socket, :payment, %{
             payment
             | method: :wallet,
               error:
                 "M-Pesa is not configured on this deployment. Choose wallet or a Vroom coin."
           })}

        source == :free_credit and socket.assigns.user.free_traveler_credits <= 0 ->
          {:noreply,
           assign(socket, :payment, %{
             payment
             | method: :free_credit,
               error: "You don't have Vroom coins yet. Choose wallet or M-Pesa."
           })}

        source == :wallet and not payment.wallet_covers ->
          shortfall = Decimal.sub(payment.fee, payment.balance)

          {:noreply,
           socket
           |> assign(:payment, %{
             payment
             | method: :wallet,
               error:
                 "Your wallet is short by #{Decimal.to_string(shortfall, :normal)} KES. Top up to pay from wallet."
           })
           |> assign(:topup, %{shortfall: shortfall})}

        source == :mpesa and not Accounts.valid_phone?(phone) ->
          {:noreply,
           assign(socket, :payment, %{
             payment
             | method: :mpesa,
               error: "Enter a valid M-Pesa number, for example +254712345678."
           })}

        true ->
          Logger.info("[PAY] stage fee requested source=#{source}")

          case safe_request_booking(socket.assigns.user, payment.trip_id, params) do
            {:ok, {:pending_driver, booking}} ->
              {:noreply, push_navigate(socket, to: "/rides/#{booking.id}")}

            {:ok, {:awaiting_payment, booking, _checkout}} ->
              {:noreply, push_navigate(socket, to: "/rides/#{booking.id}")}

            {:error, {:insufficient_funds, _fee, _balance, :traveler}} ->
              {:noreply,
               assign(socket, :payment, %{
                 socket.assigns.payment
                 | error:
                     "That payment method is not available right now. Try M-Pesa or top up your wallet."
               })}

            {:error, :seat_taken} ->
              {:noreply,
               socket
               |> assign(:seat_error, "That seat was just taken. Pick another.")
               |> assign(:payment, nil)
               |> assign(:selected_trip, reload_selected_trip(socket, payment.trip_id))
               |> assign(:selected_seats, [])}

            {:error, :already_booked} ->
              {:noreply,
               put_flash(socket, :error, "You already have an active booking on this stage.")}

            {:error, {:payment_start_failed, :payments_not_configured}} ->
              {:noreply,
               assign(socket, :payment, %{
                 socket.assigns.payment
                 | error:
                     "M-Pesa is not configured on this deployment. Choose Vroom coins or pay from your wallet."
               })}

            {:error, :payment_request_failed} ->
              {:noreply,
               assign(socket, :payment, %{
                 socket.assigns.payment
                 | error: "Could not start M-Pesa payment. Check your connection and try again."
               })}

            {:error, _reason} ->
              {:noreply,
               assign(socket, :payment, %{
                 socket.assigns.payment
                 | error: "Could not complete the payment. Try again."
               })}
          end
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

  defp safe_request_booking(user, trip_id, params) do
    try do
      Transit.request_booking(user, trip_id, params)
    rescue
      error ->
        Logger.error(
          "[PAY] stage fee crashed: #{Exception.format(:error, error, __STACKTRACE__)}"
        )

        {:error, :payment_request_failed}
    catch
      kind, reason ->
        Logger.error("[PAY] stage fee failed: #{inspect({kind, reason})}")
        {:error, :payment_request_failed}
    end
  end

  defp nav_path("explore", _), do: "/explore"
  defp nav_path("home", _), do: "/explore"

  defp nav_path("ride", user) do
    case Transit.current_booking_for(user) do
      nil -> "/explore"
      booking -> "/rides/#{booking.id}"
    end
  end

  defp nav_path("drive", _), do: "/driver"
  defp nav_path("wallet", _), do: "/wallet"
  defp nav_path(_, _), do: "/explore"

  defp apply_ai_query(socket, query) do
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
        |> assign(:ai_parsed, %{
          origin: origin,
          destination: destination,
          date: date_label(date_mode),
          time: hint,
          seats: passengers |> min(4) |> max(1),
          women_only: socket.assigns.women_only || parsed["women_only"] == true
        })
        |> search()

      _ ->
        put_flash(socket, :error, "AI could not read that search. Try the filters.")
    end
  end

  defp money(%Decimal{} = amount) do
    amount |> Decimal.round(0) |> Decimal.to_string(:normal)
  end

  defp money(value) when is_integer(value), do: Integer.to_string(value)
  defp money(value) when is_binary(value), do: value
  defp money(_), do: "0"

  defp date_label(:today), do: "Today"
  defp date_label(:tomorrow), do: "Tomorrow"
  defp date_label(:pick), do: "Pick date"

  defp date_mode_label(:today), do: "Today"
  defp date_mode_label(:tomorrow), do: "Tomorrow"
  defp date_mode_label(_), do: "Pick a date"

  defp route_meta(cards) do
    count = length(cards)

    "#{count} stage#{if count == 1, do: "", else: "s"} - AI sorted - 1,500 m pickup radius"
  end

  defp ai_example(origin, destination, passengers, date_mode) do
    when_label =
      case date_mode do
        :tomorrow -> "tomorrow morning"
        :pick -> "this evening"
        :today -> "this evening"
      end

    "#{passengers} seat#{if passengers == 1, do: "", else: "s"} from #{origin} to #{destination} #{when_label}"
  end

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

    seat_states = Transit.seats_state_for(matches)
    vehicle_impact = Transit.vehicle_impact_stats(Enum.map(matches, & &1.vehicle_id))

    cards =
      Enum.map(matches, fn trip ->
        view =
          VirtualStageWeb.ViewModels.trip_card(trip, %{
            pickup_name: socket.assigns.origin,
            dropoff_name: socket.assigns.destination,
            seats_needed: socket.assigns.passengers,
            women_only: socket.assigns.women_only,
            impact: Map.get(vehicle_impact, trip.vehicle_id)
          })

        Map.merge(view, %{
          open_seats: trip.open_seat_positions,
          booked_seats: MapSet.to_list(seat_states[trip.id].booked),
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

  # Up to three pages behind the current card, deepest first for paint order.
  defp stacked_cards(cards, index) do
    cards
    |> Enum.drop(index + 1)
    |> Enum.take(3)
    |> Enum.with_index(1)
    |> Enum.reverse()
  end

  def render(assigns) do
    assigns = assign(assigns, :current_card, Enum.at(assigns.cards, assigns.deck_index))
    assigns = assign(assigns, :stacked_cards, stacked_cards(assigns.cards, assigns.deck_index))

    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:grid lg:min-h-[calc(100dvh-4rem)] lg:max-w-[1440px] lg:grid-cols-[400px_minmax(0,1fr)] lg:items-start lg:gap-6 lg:bg-transparent lg:p-6">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />
      <div class="rounded-b-[32px] bg-brand-cyan px-6 pt-[max(env(safe-area-inset-top),0.75rem)] pb-8 text-white shadow-sm lg:sticky lg:top-20 lg:col-start-1 lg:row-span-2 lg:max-h-[calc(100dvh-6rem)] lg:overflow-y-auto lg:rounded-[28px] lg:pt-6 lg:shadow-lg">
        <div class="mt-1 flex items-start justify-between gap-3 lg:mt-4">
          <div>
            <p class="text-xs font-semibold tracking-[0.16em] text-white/70 uppercase">
              Karibu, {first_name(@user.full_name)}
            </p>

            <h1 class="mt-1 font-display text-2xl leading-tight font-extrabold">
              Where are we going today?
            </h1>
          </div>

          <.link
            navigate="/settings"
            class="grid size-11 shrink-0 place-items-center rounded-full bg-white/20 text-white"
            aria-label="Settings"
          >
            <.icon name="hero-user-circle" class="size-6" />
          </.link>
        </div>

        <form id="search-form" phx-change="search" phx-submit="search" class="mt-5 space-y-3">
          <PC.route_select
            origin={@origin}
            destination={@destination}
            stages={@stages}
            meta={route_meta(@cards)}
          />
          <input
            :if={@date_mode == :pick}
            type="date"
            name="pick_date"
            value={@pick_date}
            min={Date.to_iso8601(Date.utc_today())}
            class="min-h-11 w-full rounded-2xl border-0 bg-white/15 px-3 text-sm font-semibold text-white"
          />
        </form>

        <div class="mt-3 overflow-hidden rounded-2xl bg-white/10 ring-1 ring-white/15">
          <button
            id="search-options-toggle"
            type="button"
            phx-click="toggle_search_options"
            aria-expanded={@search_options_open}
            aria-controls="search-options"
            class="flex min-h-12 w-full items-center justify-between gap-3 px-3.5 text-left transition active:bg-white/15"
          >
            <div class="flex min-w-0 items-center gap-2.5">
              <span class="grid size-8 shrink-0 place-items-center rounded-full bg-white/15">
                <.icon name="hero-calendar-days" class="size-4" />
              </span>

              <div class="min-w-0">
                <p class="text-[11px] font-semibold tracking-[0.14em] text-white/65 uppercase">
                  {date_mode_label(@date_mode)} &middot; {@passengers} seat{if @passengers > 1,
                    do: "s"}
                </p>

                <p class="truncate text-sm font-semibold text-white">
                  {date_mode_label(@date_mode)} - {@passengers} seat{if @passengers > 1,
                    do: "s"}
                </p>
              </div>
            </div>

            <.icon
              name="hero-chevron-down"
              class={[
                "size-4 shrink-0 text-white/70 transition-transform",
                @search_options_open && "rotate-180"
              ]}
            />
          </button>

          <div
            :if={@search_options_open}
            id="search-options"
            class="border-t border-white/15 px-3.5 pt-3 pb-3.5"
          >
            <PC.date_tabs date={@date_mode} />
            <div class="mt-3">
              <div class="flex items-start justify-between gap-3">
                <div>
                  <p class="text-sm font-semibold text-white">Seats</p>

                  <p class="text-xs text-white/65">How many travelling?</p>
                </div>

                <button
                  type="button"
                  phx-click="toggle_women_only"
                  class={[
                    "inline-flex min-h-8 shrink-0 items-center gap-1.5 rounded-full px-2.5 text-[11px] font-semibold transition active:scale-95",
                    @women_only && "bg-white text-brand-slate shadow-sm",
                    !@women_only && "bg-white/15 text-white ring-1 ring-white/20 hover:bg-white/25"
                  ]}
                >
                  <.icon name="hero-user-group" class="size-3.5" /> Women only
                </button>
              </div>

              <div class="mt-2 flex flex-wrap items-center gap-2">
                <button
                  :for={n <- 1..3}
                  type="button"
                  phx-click="set_passengers"
                  phx-value-count={n}
                  aria-label={"#{n} seats"}
                  class={[
                    "grid size-11 place-items-center rounded-full font-display text-sm font-bold transition active:scale-95",
                    @passengers == n && "bg-white text-brand-slate shadow-md",
                    @passengers != n &&
                      "bg-white/15 text-white ring-1 ring-white/20 hover:bg-white/25"
                  ]}
                >
                  {n}
                </button>

                <button
                  type="button"
                  phx-click="open_custom_seats"
                  aria-label="Enter more than 3 seats"
                  class={[
                    "grid size-11 place-items-center rounded-full font-display text-base font-bold transition active:scale-95",
                    @passengers > 3 && "bg-white text-brand-slate shadow-md",
                    @passengers <= 3 &&
                      "bg-white/15 text-white ring-1 ring-white/20 hover:bg-white/25"
                  ]}
                >
                  +
                </button>
              </div>

              <form
                :if={@custom_seats_open}
                id="custom-seats-form"
                phx-submit="set_custom_passengers"
                class="mt-2 flex items-center gap-2"
              >
                <input
                  type="number"
                  name="passengers"
                  min="4"
                  max="4"
                  value={max(@passengers, 4)}
                  inputmode="numeric"
                  aria-label="Number of seats"
                  class="h-11 w-20 rounded-full border-0 bg-white/15 text-center text-sm font-bold text-white focus:ring-white/40"
                />
                <button
                  type="submit"
                  class="min-h-11 rounded-full bg-white px-4 text-xs font-bold text-brand-slate transition active:scale-95"
                >
                  Set seats
                </button>
              </form>
            </div>
          </div>
        </div>

        <form id="ai-search-form" phx-submit="ai_search" class="mt-3 flex gap-2">
          <input
            type="text"
            name="query"
            value={@ai_query}
            placeholder="Ask AI: women-only ride from Kahawa Wendani to Westlands tomorrow 7:30"
            autocomplete="off"
            enterkeyhint="search"
            aria-label="Describe your ride for AI search"
            class="min-h-11 min-w-0 w-full rounded-2xl border-0 bg-white/15 px-3 text-sm text-white placeholder:text-white/70 focus:ring-white/40"
          />
          <button
            type="submit"
            class="grid size-11 shrink-0 place-items-center rounded-2xl bg-white text-brand-cyan-deep transition active:scale-95"
            aria-label="AI search"
          >
            <.icon name="hero-sparkles" class="size-5" />
          </button>

          <button
            type="button"
            phx-click="open_help"
            class="grid size-11 shrink-0 place-items-center rounded-2xl bg-white/15 text-white ring-1 ring-white/20 transition hover:bg-white/25 active:scale-95"
            aria-label="How matching works"
          >
            <PC.support_headset_icon class="size-5" />
          </button>
        </form>

        <div class="mt-2 flex items-center justify-between gap-2">
          <p class="truncate text-[11px] text-white/75">
            Try:
            <span class="text-white/90">{ai_example(@origin, @destination, @passengers, @date_mode)}</span>
          </p>

          <button
            type="button"
            phx-click="use_ai_example"
            class="shrink-0 rounded-full bg-white/10 px-2.5 py-1 text-xs font-semibold text-white ring-1 ring-white/20 transition hover:bg-white/20 active:scale-95"
          >
            Use
          </button>
        </div>
      </div>

      <div class="-mt-5 flex-1 rounded-t-[32px] bg-white px-4 pt-5 pb-28 shadow-[0_-12px_36px_-28px_rgba(15,23,42,0.45)] lg:col-start-2 lg:row-start-1 lg:mx-auto lg:mt-0 lg:w-full lg:max-w-[760px] lg:rounded-none lg:bg-transparent lg:px-0 lg:pt-0 lg:pb-0 lg:shadow-none">
        <div
          :if={@ai_parsed}
          class="mb-3 rounded-2xl bg-brand-cyan-soft p-3 ring-1 ring-brand-cyan/25"
        >
          <div class="flex items-center justify-between">
            <p class="flex items-center gap-1.5 text-xs font-bold text-brand-cyan-deep">
              <.icon name="hero-sparkles" class="size-3.5" /> AI understood
            </p>

            <button
              type="button"
              phx-click="clear_ai"
              class="text-xs font-semibold text-brand-slate/50 transition hover:text-brand-slate"
            >
              Clear
            </button>
          </div>

          <div class="mt-2 flex flex-wrap gap-1.5">
            <span class="inline-flex items-center rounded-full bg-white px-2.5 py-1 text-[11px] font-semibold text-brand-slate ring-1 ring-brand-cyan/20">
              {@ai_parsed.origin} -> {@ai_parsed.destination}
            </span>

            <span class="inline-flex items-center rounded-full bg-white px-2.5 py-1 text-[11px] font-semibold text-brand-slate ring-1 ring-brand-cyan/20">
              {@ai_parsed.date}<span :if={@ai_parsed.time}> - {@ai_parsed.time}</span>
            </span>

            <span class="inline-flex items-center rounded-full bg-white px-2.5 py-1 text-[11px] font-semibold text-brand-slate ring-1 ring-brand-cyan/20">
              {@ai_parsed.seats} seat{if @ai_parsed.seats == 1, do: "", else: "s"}
            </span>

            <span
              :if={@ai_parsed.women_only}
              class="inline-flex items-center rounded-full bg-violet-100 px-2.5 py-1 text-[11px] font-semibold text-violet-700 ring-1 ring-violet-200"
            >
              Women only
            </span>
          </div>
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
                phx-disable-with="Saving..."
                class="min-h-12 rounded-full bg-brand-slate px-5 text-sm font-semibold text-white"
              >
                Notify me
              </button>
            </:actions>
          </PC.empty_state>
        </div>

        <div
          :if={@current_card}
          class="mb-3 flex items-center justify-center gap-3 text-[11px] font-medium text-muted"
        >
          <span class="flex items-center gap-1">
            <.icon name="hero-arrow-left" class="size-3" /> Swipe left to pass
          </span>
          <span class="size-1 rounded-full bg-slate-300"></span>
          <span class="flex items-center gap-1">
            Swipe right to match <.icon name="hero-arrow-right" class="size-3" />
          </span>
        </div>

        <div :if={@current_card} class="relative pt-2">
          <%!-- Layered deck: deepest page first so the top card paints above it. --%>
          <PC.trip_card
            :for={{card, depth} <- @stacked_cards}
            trip={card}
            position={:next}
            depth={depth}
            index={@deck_index + depth}
            total={length(@cards)}
          />
          <PC.trip_card
            trip={@current_card}
            position={:top}
            depth={0}
            index={@deck_index}
            total={length(@cards)}
          />
          <div class="mt-3">
            <PC.deck_actions
              index={@deck_index}
              total={length(@cards)}
              target={"#trip-card-#{@current_card.id}"}
            />
          </div>
        </div>
      </div>

      <div :if={@selected_trip} class="relative z-[80] lg:col-span-2">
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
        :if={@payment}
        id="stage-fee-payment"
        class="fixed inset-0 z-[90] flex items-end justify-center bg-slate-900/60 sm:items-center sm:px-4 sm:py-6"
      >
        <div class="w-full max-w-[430px] rounded-t-[32px] bg-white p-5 pb-[max(env(safe-area-inset-bottom),1.25rem)] shadow-2xl sm:rounded-[32px] sm:p-7">
          <div class="flex items-start justify-between gap-3">
            <div>
              <p class="text-xs font-semibold tracking-[0.16em] text-muted uppercase">
                Payment
              </p>

              <h2 class="mt-0.5 font-display text-xl font-bold text-brand-slate">
                Pay your booking fee
              </h2>

              <p class="mt-1 text-xs text-muted">Your seat is held while you pay.</p>
            </div>

            <button
              type="button"
              phx-click="close_payment"
              class="grid size-11 shrink-0 place-items-center rounded-full bg-app-mist text-brand-slate"
              aria-label="Back to seat picker"
            >
              <.icon name="hero-x-mark" class="size-5" />
            </button>
          </div>

          <div class="mt-5 rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100">
            <div class="flex items-center justify-between gap-3 text-sm text-slate-600">
              <span>Booking fee</span>
              <span class="font-semibold tabular-nums text-brand-slate">
                {money(@payment.fee)} KES
              </span>
            </div>

            <div class="mt-2 flex items-center justify-between gap-3 text-sm text-slate-600">
              <span>Free credits</span>
              <span class="font-semibold text-brand-slate">{@payment.credits}</span>
            </div>

            <div class="mt-2 flex items-center justify-between gap-3 text-sm text-slate-600">
              <span>Wallet balance</span>
              <span class="font-semibold tabular-nums text-brand-slate">
                {money(@payment.balance)} KES
              </span>
            </div>

            <div class="mt-3 flex items-center justify-between gap-3 border-t border-slate-200/70 pt-3 text-sm">
              <span class="font-semibold text-brand-slate">
                {if @payment.method == :free_credit, do: "Covered by credit", else: "Total due now"}
              </span>

              <span class="font-display text-lg font-extrabold tabular-nums text-brand-slate">
                {if @payment.method == :free_credit, do: "KES 0", else: "#{money(@payment.fee)} KES"}
              </span>
            </div>
          </div>

          <p :if={@payment.error} class="mt-3 text-center text-xs font-semibold text-rose-600">
            {@payment.error}
          </p>

          <div class="mt-4">
            <p class="text-[11px] font-bold tracking-[0.14em] text-muted uppercase">
              Choose how to pay
            </p>

            <div class="mt-2 space-y-2">
              <button
                type="button"
                id="payment-method-coins"
                phx-click="select_payment_method"
                phx-value-method="free_credit"
                class={[
                  "flex w-full items-center justify-between gap-3 rounded-2xl px-4 py-3 text-left ring-1 transition",
                  @payment.method == :free_credit && "bg-emerald-50 ring-emerald-300",
                  @payment.method != :free_credit && "bg-white ring-slate-200 hover:bg-app-mist"
                ]}
              >
                <span class="flex items-center gap-3">
                  <.icon name="hero-sparkles" class="size-5 shrink-0 text-emerald-600" />
                  <span>
                    <span class="block text-sm font-bold text-brand-slate">Vroom coins</span>
                    <span class="block text-[11px] text-muted">
                      {@payment.credits} coins available - no cash needed
                    </span>
                  </span>
                </span>

                <span class="flex items-center gap-1">
                  <span class="rounded-full bg-emerald-100 px-2 py-0.5 text-[10px] font-bold text-emerald-700">
                    Best value
                  </span>

                  <span
                    :if={@payment.method == :free_credit}
                    class="grid size-5 place-items-center rounded-full bg-emerald-600 text-white"
                  >
                    <.icon name="hero-check" class="size-3" />
                  </span>
                </span>
              </button>

              <button
                type="button"
                id="payment-method-wallet"
                phx-click="select_payment_method"
                phx-value-method="wallet"
                class={[
                  "flex w-full items-center justify-between gap-3 rounded-2xl px-4 py-3 text-left ring-1 transition",
                  @payment.method == :wallet && "bg-brand-cyan-soft ring-brand-cyan/40",
                  @payment.method != :wallet && "bg-white ring-slate-200 hover:bg-app-mist"
                ]}
              >
                <span class="flex items-center gap-3">
                  <.icon name="hero-wallet" class="size-5 shrink-0 text-brand-cyan-deep" />
                  <span>
                    <span class="block text-sm font-bold text-brand-slate">Vroom wallet</span>
                    <span class="block text-[11px] text-muted">
                      {if @payment.wallet_covers,
                        do: "Balance #{money(@payment.balance)} KES - instant",
                        else:
                          "Balance #{money(@payment.balance)} KES - short by #{money(Decimal.sub(@payment.fee, @payment.balance))} KES"}
                    </span>
                  </span>
                </span>

                <span
                  :if={@payment.method == :wallet}
                  class="grid size-5 place-items-center rounded-full bg-brand-cyan text-white"
                >
                  <.icon name="hero-check" class="size-3" />
                </span>
              </button>

              <button
                type="button"
                id="payment-method-mpesa"
                phx-click="select_payment_method"
                phx-value-method="mpesa"
                disabled={!@payments_available?}
                class={[
                  "flex w-full items-center justify-between gap-3 rounded-2xl px-4 py-3 text-left ring-1 transition disabled:cursor-not-allowed disabled:opacity-50",
                  @payment.method == :mpesa && "bg-brand-cyan-soft ring-brand-cyan/40",
                  @payment.method != :mpesa && "bg-white ring-slate-200 hover:bg-app-mist"
                ]}
              >
                <span class="flex items-center gap-3">
                  <.icon name="hero-device-phone-mobile" class="size-5 shrink-0 text-brand-cyan-deep" />
                  <span>
                    <span class="block text-sm font-bold text-brand-slate">M-Pesa</span>
                    <span class="block text-[11px] text-muted">
                      {if @payments_live?,
                        do: "STK push to your phone - secure Lipa na M-Pesa",
                        else: "Not configured - use wallet or a Vroom coin"}
                    </span>
                  </span>
                </span>

                <span
                  :if={@payment.method == :mpesa}
                  class="grid size-5 place-items-center rounded-full bg-brand-cyan text-white"
                >
                  <.icon name="hero-check" class="size-3" />
                </span>
              </button>
            </div>
          </div>

          <form
            :if={@payment.method == :mpesa}
            id="mpesa-phone-form"
            phx-change="payment_phone"
            class="mt-3 rounded-2xl bg-app-mist p-3 ring-1 ring-slate-100"
          >
            <label for="mpesa-phone" class="block text-[11px] font-semibold text-brand-slate">
              M-Pesa number
            </label>

            <p class="text-[10px] text-muted">
              Defaults to the traveler's number - edit it if someone else is paying.
            </p>

            <input
              id="mpesa-phone"
              type="tel"
              name="mpesa_phone"
              value={@payment.phone}
              autocomplete="tel"
              inputmode="tel"
              placeholder="+254 7XX XXX XXX"
              class="mt-1 min-h-11 w-full rounded-xl border border-slate-200 bg-white px-3 text-sm font-semibold text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
            />
          </form>

          <button
            type="button"
            id="pay-stage-fee-button"
            phx-click="pay_stage_fee"
            phx-value-source={@payment.method}
            class={[
              "mt-5 min-h-12 w-full rounded-full px-4 text-sm font-bold text-white shadow-sm transition",
              @payment.method == :free_credit && "bg-emerald-600 hover:brightness-105",
              @payment.method == :wallet && "bg-brand-slate hover:brightness-110",
              @payment.method == :mpesa && "bg-brand-cyan hover:brightness-105"
            ]}
          >
            {case @payment.method do
              :free_credit ->
                "Use 1 free credit"

              :wallet ->
                "Pay #{money(@payment.fee)} KES from wallet"

              :mpesa ->
                "Lipa Na M-Pesa"
            end}
          </button>

          <p
            :if={@payment.method == :mpesa and @payments_live?}
            class="mt-3 text-center text-[11px] leading-relaxed text-slate-500"
          >
            An M-Pesa STK push will be sent to <span class="font-semibold">{@payment.phone}</span>.
            Enter your PIN on your phone. You only pay Vroom's booking fee here -
            the driver's fuel share is paid directly at the stage.
          </p>

          <p
            :if={@payment.method == :wallet}
            class="mt-3 text-center text-[11px] leading-relaxed text-slate-500"
          >
            Your booking fee will be paid from your wallet
            as soon as the payment clears - no STK push needed.
          </p>

          <p
            :if={@payment.method == :free_credit}
            class="mt-3 text-center text-[11px] leading-relaxed text-slate-500"
          >
            This booking is covered by one free traveler credit. No cash moves now;
            fuel share is paid directly at the stage.
          </p>

          <button
            type="button"
            phx-click="close_payment"
            class="mt-3 min-h-11 w-full rounded-full text-sm font-semibold text-brand-slate ring-1 ring-slate-200"
          >
            Back to seats
          </button>
        </div>
      </div>

      <div
        :if={@topup}
        id="wallet-topup-modal"
        class="fixed inset-0 z-50 flex items-end justify-center bg-slate-900/50 px-0 sm:px-4"
      >
        <div class="w-full max-w-[430px] rounded-t-[32px] bg-white px-5 pt-5 pb-8 shadow-2xl">
          <h2 class="font-display text-xl font-bold text-brand-slate">Top up to join this stage</h2>

          <p class="mt-1 text-sm text-muted">
            Your wallet is short by <span class="font-semibold text-brand-slate">{@topup.shortfall} KES</span>.
            Top up your wallet to cover the difference.
          </p>

          <div :if={!@topup[:checkout]} class="mt-4">
            <button
              type="button"
              phx-click="topup"
              phx-disable-with="Sending STK push..."
              class="min-h-12 w-full rounded-full bg-brand-cyan py-3 text-sm font-bold text-white"
            >
              Lipa Na M-Pesa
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

      <div
        :if={@show_help}
        id="help-modal"
        class="fixed inset-0 z-[60] flex items-end justify-center sm:items-center sm:px-4"
      >
        <button
          type="button"
          phx-click="close_help"
          aria-label="Close help"
          class="absolute inset-0 cursor-default bg-slate-900/50"
        ></button>
        <div class="relative w-full max-w-[430px] rounded-t-[32px] bg-white p-6 pb-8 shadow-2xl sm:rounded-[28px]">
          <div class="flex items-start justify-between gap-3">
            <div class="flex items-center gap-2.5">
              <span class="grid size-10 place-items-center rounded-2xl bg-brand-cyan-soft text-brand-cyan-deep">
                <PC.support_headset_icon class="size-5" />
              </span>

              <h2 class="font-display text-lg font-bold text-brand-slate">How matching works</h2>
            </div>

            <button
              type="button"
              phx-click="close_help"
              aria-label="Close help"
              class="grid size-9 place-items-center rounded-full bg-app-mist text-muted transition hover:bg-slate-200"
            >
              <.icon name="hero-x-mark" class="size-4" />
            </button>
          </div>

          <p class="mt-4 text-sm leading-relaxed text-slate-600">
            Swipe right to pick a seat. Your booking fee is shown before you pay,
            the 4 digit handshake PIN is verified.
          </p>

          <p class="mt-3 rounded-2xl bg-app-mist p-3 text-xs leading-relaxed text-brand-slate">
            Swipe left to pass a stage and the next best match comes forward. You
            can also tap the buttons below the card.
          </p>
        </div>
      </div>

      <%!-- The seat picker is a full-screen sheet. Hide the sticky nav while it
           is open so the Confirm and book CTA can never sit under it on short
           screens. --%>
      <PC.bottom_nav :if={is_nil(@selected_trip)} active={:explore} role={@role} />
    </div>
    """
  end

  defp first_name(nil), do: "commuter"
  defp first_name(name), do: name |> String.split() |> List.first()

  @doc false
  def ai_search(assigns), do: assigns
end
