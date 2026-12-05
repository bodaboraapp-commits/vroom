defmodule VirtualStageWeb.PreviewLive do
  @moduledoc """
  Early-iteration product preview for Vroom (PROJECT_SPEC-v2).

  A single LiveView that walks through the whole promise of the product with
  in-memory fixtures: AI commute parsing, the swipe deck, the right-hand-drive
  seat map, the 15-minute response window, the 4-digit handshake and the
  Lipa na Pochi reveal — plus the driver and wallet sides.

  No `VirtualStage.Repo` reads or writes happen here on purpose: this screen is
  the design/behaviour reference that the production LiveViews are built
  against, and it must stay reviewable while those are still in progress.
  """
  use VirtualStageWeb, :live_view

  alias VirtualStageWeb.PreviewComponents
  alias VirtualStageWeb.PreviewData

  @screens [:home, :explore, :seats, :ride, :drive, :create, :wallet]
  @stage_fee 30
  @driver_fee 50
  @trip_pin "4826"

  @screens_list [
    %{key: :home, icon: "hero-home", title: "Welcome", hint: "Launch offer + AI search entry"},
    %{key: :explore, icon: "hero-map", title: "Explore", hint: "Swipe deck + AI commute parser"},
    %{key: :seats, icon: "hero-car", title: "Seat map", hint: "RHD top-down seat picker"},
    %{key: :ride, icon: "hero-key", title: "Handshake", hint: "PIN → Lipa na Pochi reveal"},
    %{
      key: :drive,
      icon: "hero-steering-wheel",
      title: "Driver",
      hint: "Incoming request + PIN keypad"
    },
    %{
      key: :create,
      icon: "hero-plus",
      title: "Create stage",
      hint: "AI fuel + safe-stage advisor"
    },
    %{key: :wallet, icon: "hero-wallet", title: "Wallet", hint: "Credits, refunds, ledger"}
  ]

  @impl true
  def mount(params, _session, socket) do
    traveler = PreviewData.traveler()
    trips = PreviewData.trips()
    create = PreviewData.create_defaults()

    socket =
      socket
      |> assign(:page_title, "Early iteration preview")
      |> assign(:screens, @screens_list)
      |> assign(:screen, initial_screen(params["screen"]))
      |> assign(:embed, params["embed"] == "1")
      |> assign(:traveler, traveler)
      |> assign(:search, PreviewData.search())
      |> assign(:trips, trips)
      |> assign(:deck, trips)
      |> assign(:trip_index, 0)
      |> assign(:trip, hd(trips))
      |> assign(:booking_trip, hd(trips))
      |> assign(:seats, [])
      |> assign(:booking, PreviewData.active_booking())
      |> assign(:driver, PreviewData.driver())
      |> assign(:driver_request, PreviewData.driver_request())
      |> assign(:request_state, :pending)
      |> assign(:driver_pin, "")
      |> assign(:driver_pin_error, nil)
      |> assign(:driver_pin_attempts, 0)
      |> assign(:create, create)
      |> assign(:create_form, create_form(create))
      |> assign(:wallet, %{balance: traveler.wallet, credits: traveler.credits})
      |> assign(:wallet_tx, PreviewData.wallet_transactions())
      |> assign(:ai, %{query: "", thinking: false, parsed: nil})
      |> assign(:ai_form, to_form(%{"query" => ""}, as: :ai))
      |> assign(:ai_example, hd(PreviewData.ai_examples()))
      |> assign(:ai_examples, PreviewData.ai_examples())
      |> assign(:vibes, PreviewData.vibes())
      |> assign(:landmarks, PreviewData.landmarks())
      |> assign(:chat_guard, nil)
      |> assign(:chat_form, to_form(%{"message" => ""}, as: :chat))
      |> assign(:copied_label, nil)
      |> assign(:show_topup, false)

    if connected?(socket), do: Process.send_after(self(), :tick, 1_000)

    {:ok, socket}
  end

  @impl true
  def handle_info(:tick, socket) do
    socket =
      socket
      |> tick_booking()
      |> tick_request()
      |> schedule_tick()

    {:noreply, socket}
  end

  def handle_info({:ai_result, query}, socket) do
    {parsed, search} = parse_commute(query, socket.assigns.search)

    socket =
      socket
      |> assign(:ai, %{query: query, thinking: false, parsed: parsed})
      |> assign(:search, search)
      |> refresh_deck()

    {:noreply,
     put_flash(
       socket,
       :info,
       "AI parsed your commute — #{length(socket.assigns.deck)} stages match."
     )}
  end

  def handle_info(:scan_done, socket) do
    create = %{
      socket.assigns.create
      | scanning: false,
        plate: "KDJ 421X",
        make_model: "Toyota Axio",
        color: "Silver",
        layout: :sedan,
        total_seats: 4,
        seats: layout_seats(:sedan),
        ai_layout: "AI detected 4 seats · RHD sedan"
    }

    socket =
      socket
      |> assign(:create, create)
      |> assign(:create_form, create_form(create))
      |> put_flash(:info, "Vision AI read the plate: KDJ 421X · 4-seat RHD sedan")

    {:noreply, socket}
  end

  def handle_info(:share_done, socket) do
    create = %{
      socket.assigns.create
      | share_generating: false,
        share_copy: PreviewData.whatsapp_copy()
    }

    socket =
      socket
      |> assign(:create, create)
      |> put_flash(:info, "AI wrote a WhatsApp caption for your stage.")

    {:noreply, socket}
  end

  def handle_info(_message, socket), do: {:noreply, socket}

  @impl true
  def handle_event("goto", %{"screen" => screen}, socket) do
    screen = parse_screen(screen)

    socket =
      socket
      |> assign(:screen, screen)
      |> go_to(screen)
      |> push_event("screen", %{screen: screen})

    {:noreply, socket}
  end

  def handle_event("swap_route", _params, socket) do
    search = %{
      socket.assigns.search
      | origin: socket.assigns.search.destination,
        destination: socket.assigns.search.origin
    }

    {:noreply,
     assign(socket, :search, search) |> put_flash(:info, "Swapped your pickup and drop-off.")}
  end

  def handle_event("set_date", %{"date" => date}, socket) do
    date =
      case date do
        "tomorrow" -> :tomorrow
        "pick" -> :pick
        _ -> :today
      end

    socket =
      socket
      |> assign(:search, %{socket.assigns.search | date: date})
      |> refresh_deck()

    {:noreply, socket}
  end

  def handle_event("set_passengers", %{"count" => count}, socket) do
    passengers = count |> String.to_integer() |> clamp(1, 4)

    socket =
      socket
      |> assign(:search, %{socket.assigns.search | passengers: passengers})
      |> refresh_deck()
      |> put_flash(
        :info,
        "Looking for #{passengers} seat#{if passengers > 1, do: "s", else: ""}."
      )

    {:noreply, socket}
  end

  def handle_event("toggle_women_only", _params, socket) do
    women_only = !socket.assigns.search.women_only

    socket =
      socket
      |> assign(:search, %{socket.assigns.search | women_only: women_only})
      |> refresh_deck()

    {:noreply,
     put_flash(
       socket,
       :info,
       if(women_only, do: "Women-only filter on.", else: "Showing all verified drivers.")
     )}
  end

  def handle_event("pass", _params, socket) do
    case next_trip(socket) do
      {:ok, socket} ->
        {:noreply, socket}

      :done ->
        {:noreply,
         socket
         |> assign(:trip, nil)
         |> put_flash(:info, "Deck cleared — save a route alert for new stages.")}
    end
  end

  def handle_event("match", _params, socket) do
    case socket.assigns.trip do
      nil ->
        {:noreply, put_flash(socket, :error, "No stage selected. Restart the deck first.")}

      trip ->
        socket =
          socket
          |> assign(:booking_trip, trip)
          |> assign(:seats, [])
          |> assign(:screen, :seats)
          |> push_event("screen", %{screen: :seats})
          |> put_flash(
            :info,
            "It's a match with #{first_name(trip.driver.name)} — pick your seat."
          )

        {:noreply, socket}
    end
  end

  def handle_event("restart_deck", _params, socket) do
    deck = socket.assigns.deck
    trip = List.first(deck)

    {:noreply,
     socket
     |> assign(:trip_index, 0)
     |> assign(:trip, trip)
     |> put_flash(:info, "Deck restarted.")}
  end

  def handle_event("notify_me", _params, socket) do
    {:noreply,
     put_flash(
       socket,
       :info,
       "Route alert saved — AI will SMS you when a stage opens on this corridor."
     )}
  end

  def handle_event("select_seat", %{"seat" => seat}, socket) do
    trip = socket.assigns.booking_trip || socket.assigns.trip
    booked = booked_seats(trip)
    seats = socket.assigns.seats

    cond do
      is_nil(trip) or seat in booked or seat not in open_seats(trip) ->
        {:noreply, socket}

      seat in seats ->
        {:noreply, assign(socket, :seats, List.delete(seats, seat))}

      length(seats) >= trip.seats_left ->
        {:noreply, put_flash(socket, :error, "Only #{trip.seats_left} seats left on this stage.")}

      true ->
        {:noreply, assign(socket, :seats, seats ++ [seat])}
    end
  end

  def handle_event("any_seat", _params, socket) do
    trip = socket.assigns.booking_trip || socket.assigns.trip
    open = open_seats(trip) -- booked_seats(trip)

    case open -- socket.assigns.seats do
      [seat | _] -> {:noreply, assign(socket, :seats, socket.assigns.seats ++ [seat])}
      [] -> {:noreply, put_flash(socket, :error, "No open seats left on this stage.")}
    end
  end

  def handle_event("confirm_seats", _params, socket) do
    trip = socket.assigns.booking_trip || socket.assigns.trip
    open = open_seats(trip) -- booked_seats(trip)
    seats = if socket.assigns.seats == [], do: Enum.take(open, 1), else: socket.assigns.seats
    seats = Enum.reject(seats, &is_nil/1)
    count = length(seats)
    price = Map.get(trip || %{}, :price, 250)

    booking = %{
      PreviewData.active_booking()
      | seats: count,
        seat: List.first(seats),
        layout: Map.get(trip || %{}, :layout, :sedan),
        total_seats: Map.get(trip || %{}, :total_seats, 4),
        seat_note: Map.get(trip || %{}, :seat_note, "4-seat sedan · RHD"),
        fuel_total: price * count,
        stage_fee: @stage_fee * count,
        status: :pending,
        seconds_left: 900
    }

    socket =
      socket
      |> assign(:booking, booking)
      |> assign(:booking_trip, trip)
      |> assign(:screen, :ride)
      |> push_event("screen", %{screen: :ride})
      |> put_flash(
        :info,
        "#{count} seat#{if count > 1, do: "s"} held · KES #{booking.stage_fee} stage fee reserved."
      )

    {:noreply, socket}
  end

  def handle_event("demo_driver_accept", _params, socket) do
    booking = %{socket.assigns.booking | status: :accepted}

    socket =
      socket
      |> assign(:booking, booking)
      |> append_chat(:ai, "Suggested meetup: Rubis Petrol Station exit along Thika Superhighway.")
      |> put_flash(
        :info,
        "#{first_name(socket.assigns.booking_trip.driver.name)} accepted — meet at the Rubis forecourt."
      )

    {:noreply, socket}
  end

  def handle_event("demo_verify_pin", _params, socket) do
    booking = %{socket.assigns.booking | status: :in_transit}

    socket =
      socket
      |> assign(:booking, booking)
      |> append_chat(:ai, "Handshake verified. Pay the fuel share directly via Lipa na Pochi.")
      |> put_flash(
        :info,
        "PIN verified — Lipa na Pochi unlocked. Pay KES #{booking.fuel_total} directly."
      )

    {:noreply, socket}
  end

  def handle_event("demo_decline", _params, socket) do
    booking = %{socket.assigns.booking | status: :declined}

    socket =
      socket
      |> assign(:booking, booking)
      |> refund_stage_fee(booking.stage_fee)
      |> put_flash(:error, "Driver declined — KES #{booking.stage_fee} credited to your wallet.")

    {:noreply, socket}
  end

  def handle_event("reset_booking", _params, socket) do
    {:noreply,
     socket
     |> assign(:booking, PreviewData.active_booking())
     |> assign(:seats, [])
     |> assign(:chat_guard, nil)
     |> put_flash(:info, "Booking preview reset.")}
  end

  def handle_event("ai_query_change", %{"ai" => %{"query" => query}}, socket) do
    {:noreply,
     socket
     |> assign(:ai, %{socket.assigns.ai | query: query})
     |> assign(:ai_form, to_form(%{"query" => query}, as: :ai))}
  end

  def handle_event("run_ai_search", %{"ai" => %{"query" => query}}, socket) do
    query = String.trim(query)

    if query == "" do
      {:noreply, put_flash(socket, :error, "Tell the AI where you're going — try the example.")}
    else
      Process.send_after(self(), {:ai_result, query}, 900)

      {:noreply,
       socket
       |> assign(:ai, %{socket.assigns.ai | query: query, thinking: true, parsed: nil})
       |> assign(:ai_form, to_form(%{"query" => query}, as: :ai))}
    end
  end

  def handle_event("use_ai_example", _params, socket) do
    examples = PreviewData.ai_examples()
    index = Enum.find_index(examples, &(&1 == socket.assigns.ai_example)) || -1
    query = Enum.at(examples, rem(index + 1, length(examples)))

    {:noreply,
     socket
     |> assign(:ai_example, query)
     |> assign(:ai, %{socket.assigns.ai | query: query, parsed: nil, thinking: false})
     |> assign(:ai_form, to_form(%{"query" => query}, as: :ai))}
  end

  def handle_event("clear_ai", _params, socket) do
    socket =
      socket
      |> assign(:ai, %{query: "", thinking: false, parsed: nil})
      |> assign(:ai_form, to_form(%{"query" => ""}, as: :ai))
      |> assign(:search, %{socket.assigns.search | women_only: false})
      |> refresh_deck()

    {:noreply, put_flash(socket, :info, "AI filters cleared.")}
  end

  def handle_event("copied", %{"label" => label}, socket) do
    {:noreply, put_flash(socket, :info, "#{String.capitalize(label)} copied to clipboard.")}
  end

  def handle_event("toggle_online", _params, socket) do
    driver = %{socket.assigns.driver | online: !socket.assigns.driver.online}

    {:noreply,
     socket
     |> assign(:driver, driver)
     |> put_flash(
       :info,
       if(driver.online, do: "You're online — matching is live.", else: "You're offline.")
     )}
  end

  def handle_event("driver_accept", _params, socket) do
    {:noreply,
     socket
     |> assign(:request_state, :accepted)
     |> assign(:driver_pin, "")
     |> assign(:driver_pin_error, nil)
     |> put_flash(
       :info,
       "Match accepted · KES #{@driver_fee} stage fee charged (free driver credit)."
     )}
  end

  def handle_event("driver_decline", _params, socket) do
    {:noreply,
     socket
     |> assign(:request_state, :declined)
     |> put_flash(:error, "Request declined — traveler's stage fee auto-refunded to wallet.")}
  end

  def handle_event("driver_pin_digit", %{"digit" => digit}, socket) do
    pin = String.slice(socket.assigns.driver_pin <> digit, 0, 4)
    {:noreply, socket |> assign(:driver_pin, pin) |> assign(:driver_pin_error, nil)}
  end

  def handle_event("driver_pin_clear", _params, socket) do
    {:noreply, socket |> assign(:driver_pin, "") |> assign(:driver_pin_error, nil)}
  end

  def handle_event("driver_pin_verify", _params, socket) do
    if socket.assigns.driver_pin == @trip_pin do
      {:noreply,
       socket
       |> assign(:request_state, :in_transit)
       |> assign(:driver_pin_error, nil)
       |> put_flash(
         :info,
         "Handshake verified · trip started · Pochi card unlocked for the traveler."
       )}
    else
      attempts = socket.assigns.driver_pin_attempts + 1

      {:noreply,
       socket
       |> assign(:driver_pin_attempts, attempts)
       |> assign(:driver_pin, "")
       |> assign(:driver_pin_error, "Incorrect PIN · #{5 - attempts} attempts left")}
    end
  end

  def handle_event("new_request", _params, socket) do
    {:noreply,
     socket
     |> assign(:driver_request, PreviewData.driver_request())
     |> assign(:request_state, :pending)
     |> assign(:driver_pin, "")
     |> assign(:driver_pin_error, nil)
     |> assign(:driver_pin_attempts, 0)}
  end

  def handle_event("create_change", %{"create" => params}, socket) do
    create = socket.assigns.create

    price =
      case Integer.parse(to_string(params["price"] || create.price)) do
        {value, _} -> clamp(value, 50, 2000)
        :error -> create.price
      end

    create = %{
      create
      | origin: value_or(params["origin"], create.origin),
        destination: value_or(params["destination"], create.destination),
        departure: value_or(params["departure"], create.departure),
        price: price
    }

    socket = assign(socket, :create, create) |> assign(:create_form, create_form(create))

    {:noreply, socket}
  end

  def handle_event("toggle_open_seat", %{"seat" => seat}, socket) do
    seats = socket.assigns.create.seats
    layout_seats = layout_seats(socket.assigns.create.layout)

    seats =
      cond do
        seat not in layout_seats -> seats
        seat in seats and length(seats) == 1 -> seats
        seat in seats -> List.delete(seats, seat)
        true -> Enum.filter(layout_seats, &(&1 in seats or &1 == seat))
      end

    socket = socket |> assign(:create, %{socket.assigns.create | seats: Enum.uniq(seats)})

    {:noreply,
     if(length(seats) == 1 and seat in seats,
       do: put_flash(socket, :error, "Keep at least one seat open."),
       else: socket
     )}
  end

  def handle_event("set_seat_layout", %{"layout" => layout}, socket) do
    layout = if layout == "hatch", do: :hatch, else: :sedan
    seats = layout_seats(layout)

    create = %{
      socket.assigns.create
      | layout: layout,
        total_seats: length(seats),
        seats: seats,
        ai_layout: "AI matched #{length(seats)} seats · RHD #{layout_label(layout)}"
    }

    {:noreply,
     socket
     |> assign(:create, create)
     |> put_flash(:info, "Seat layout switched to #{length(seats)} passenger seats.")}
  end

  def handle_event("toggle_vibe", %{"vibe" => vibe}, socket) do
    vibes = socket.assigns.create.vibes

    vibes =
      if vibe in vibes,
        do: List.delete(vibes, vibe),
        else: Enum.take(vibes ++ [vibe], 3)

    {:noreply, assign(socket, :create, %{socket.assigns.create | vibes: vibes})}
  end

  def handle_event("price_step", %{"delta" => delta}, socket) do
    create = socket.assigns.create
    price = clamp(create.price + String.to_integer(delta), 50, 2000)
    create = %{create | price: price}

    {:noreply,
     socket
     |> assign(:create, create)
     |> assign(:create_form, create_form(create))}
  end

  def handle_event("use_suggested_fuel", _params, socket) do
    create = %{socket.assigns.create | price: socket.assigns.create.advisor.suggested}

    {:noreply,
     socket
     |> assign(:create, create)
     |> assign(:create_form, create_form(create))
     |> put_flash(:info, "AI recommended fuel split applied.")}
  end

  def handle_event("ai_scan_vehicle", _params, socket) do
    create = %{socket.assigns.create | scanning: true}
    Process.send_after(self(), :scan_done, 1_100)
    {:noreply, assign(socket, :create, create)}
  end

  def handle_event("generate_share_copy", _params, socket) do
    create = %{socket.assigns.create | share_generating: true}
    Process.send_after(self(), :share_done, 900)
    {:noreply, assign(socket, :create, create)}
  end

  def handle_event("publish_trip", _params, socket) do
    create = socket.assigns.create
    driver = socket.assigns.driver

    trip = %{
      id: "custom-#{System.unique_integer([:positive])}",
      driver: %{
        name: driver.name,
        initials: driver.initials,
        rating: driver.rating,
        rides: driver.rides,
        verified: true,
        tone: :cyan
      },
      vehicle: %{make_model: create.make_model, color: create.color, plate: create.plate},
      layout: create.layout,
      total_seats: length(layout_seats(create.layout)),
      seat_note:
        "#{length(layout_seats(create.layout))}-seat #{layout_label(create.layout)} · RHD",
      origin: create.origin,
      destination: create.destination,
      via: "Thika Road",
      departure: format_time(create.departure),
      arrival: "8:00 AM",
      duration: "45 min",
      pickup: "#{create.origin} stage · 2 min walk",
      dropoff: "#{create.destination} · main stage",
      price: create.price,
      seats_left: length(create.seats),
      match: 94,
      women_only: false,
      vibes: create.vibes,
      ai_summary: "Freshly published stage — AI summary appears after your first reviews.",
      ai_tip: "Meet at the Rubis forecourt, under the canopy.",
      landmarks: ["Rubis Petrol Station", "Kahawa Sukari Footbridge"],
      stops: [
        %{name: create.origin, time: format_time(create.departure)},
        %{name: "Roysambu", time: "7:38 AM"},
        %{name: create.destination, time: "8:00 AM"}
      ]
    }

    trips = [trip | socket.assigns.trips]

    socket =
      socket
      |> assign(:trips, trips)
      |> assign(:create, PreviewData.create_defaults())
      |> assign(:create_form, create_form(PreviewData.create_defaults()))
      |> refresh_deck()
      |> assign(:screen, :drive)
      |> push_event("screen", %{screen: :drive})
      |> put_flash(
        :info,
        "Stage published · #{length(create.seats)} seats open · share link ready."
      )

    {:noreply, socket}
  end

  def handle_event("open_topup", _params, socket) do
    {:noreply, assign(socket, :show_topup, true)}
  end

  def handle_event("close_topup", _params, socket) do
    {:noreply, assign(socket, :show_topup, false)}
  end

  def handle_event("topup", %{"amount" => amount}, socket) do
    amount = amount |> String.to_integer() |> clamp(50, 5_000)

    transaction = %{
      type: :topup,
      title: "M-Pesa STK top-up",
      subtitle: "Just now · simulated",
      amount: amount,
      pretty: "+ KES #{amount}",
      icon: "hero-phone"
    }

    wallet = %{socket.assigns.wallet | balance: socket.assigns.wallet.balance + amount}

    {:noreply,
     socket
     |> assign(:wallet, wallet)
     |> assign(:wallet_tx, [transaction | socket.assigns.wallet_tx])
     |> assign(:show_topup, false)
     |> put_flash(:info, "M-Pesa STK push simulated · KES #{amount} added to your wallet.")}
  end

  def handle_event("send_chat", %{"chat" => %{"message" => message}}, socket) do
    message = String.trim(message)

    if message == "" do
      {:noreply, socket}
    else
      {sanitized, guarded?} = ai_guard(message)
      at = "7:0#{rem(length(socket.assigns.booking.chat), 6) + 1} AM"

      socket =
        socket
        |> append_chat(:traveler, sanitized, at)
        |> assign(:chat_form, to_form(%{"message" => ""}, as: :chat))
        |> assign(
          :chat_guard,
          if(guarded?,
            do: "AI Guard hid a phone number. Exchange contacts after the PIN handshake.",
            else: nil
          )
        )

      {:noreply, socket}
    end
  end

  def handle_event("dismiss_guard", _params, socket) do
    {:noreply, assign(socket, :chat_guard, nil)}
  end

  def handle_event("clear_chat_guard", _params, socket) do
    {:noreply, assign(socket, :chat_guard, nil)}
  end

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  # ---------------------------------------------------------------------------
  # Tick + timers
  # ---------------------------------------------------------------------------

  defp schedule_tick(socket) do
    if connected?(socket), do: Process.send_after(self(), :tick, 1_000)
    socket
  end

  defp tick_booking(socket) do
    booking = socket.assigns.booking

    if booking.status == :pending and booking.seconds_left > 0 do
      seconds = booking.seconds_left - 1
      socket = assign(socket, :booking, %{booking | seconds_left: seconds})

      if seconds == 0 do
        socket
        |> assign(:booking, %{booking | seconds_left: 0, status: :declined})
        |> refund_stage_fee(booking.stage_fee)
        |> put_flash(
          :error,
          "15 minutes passed — KES #{booking.stage_fee} auto-refunded to your wallet."
        )
      else
        socket
      end
    else
      socket
    end
  end

  defp tick_request(socket) do
    if socket.assigns.request_state == :pending do
      request = socket.assigns.driver_request
      seconds = max(request.seconds_left - 1, 0)

      socket = assign(socket, :driver_request, %{request | seconds_left: seconds})

      if seconds == 0 do
        assign(socket, :request_state, :expired)
      else
        socket
      end
    else
      socket
    end
  end

  # ---------------------------------------------------------------------------
  # Deck + navigation
  # ---------------------------------------------------------------------------

  defp refresh_deck(socket) do
    search = socket.assigns.search

    deck =
      socket.assigns.trips
      |> then(fn trips ->
        if search.women_only, do: Enum.filter(trips, & &1.women_only), else: trips
      end)
      |> Enum.filter(&(&1.seats_left >= search.passengers))

    socket
    |> assign(:deck, deck)
    |> assign(:trip_index, 0)
    |> assign(:trip, List.first(deck))
  end

  defp next_trip(socket) do
    index = socket.assigns.trip_index + 1
    deck = socket.assigns.deck

    if index < length(deck) do
      {:ok, socket |> assign(:trip_index, index) |> assign(:trip, Enum.at(deck, index))}
    else
      :done
    end
  end

  defp go_to(socket, :seats) do
    trip = socket.assigns.trip || socket.assigns.booking_trip

    socket
    |> assign(:booking_trip, trip)
    |> assign(:seats, [])
  end

  defp go_to(socket, :create),
    do: assign(socket, :create_form, create_form(socket.assigns.create))

  defp go_to(socket, _screen), do: socket

  defp parse_screen(screen) when is_atom(screen), do: screen

  defp parse_screen(screen) do
    Enum.find(@screens, :home, &(Atom.to_string(&1) == screen))
  end

  # Deep-link for the embedded landing-page iframe, e.g.
  # `/preview?embed=1&screen=explore`. Unknown values fall back to the home
  # screen. The query string never reaches user-controlled atoms.
  defp initial_screen(nil), do: :home
  defp initial_screen(screen) when is_binary(screen), do: parse_screen(screen)
  defp initial_screen(_), do: :home

  # ---------------------------------------------------------------------------
  # Booking helpers
  # ---------------------------------------------------------------------------

  defp refund_stage_fee(socket, amount) do
    transaction = %{
      type: :refund,
      title: "Decline refund",
      subtitle: "Just now · auto-credit",
      amount: amount,
      pretty: "+ KES #{amount}",
      icon: "hero-arrow-path"
    }

    wallet = %{socket.assigns.wallet | balance: socket.assigns.wallet.balance + amount}

    assign(socket, :wallet, wallet)
    |> assign(:wallet_tx, [transaction | socket.assigns.wallet_tx])
  end

  defp append_chat(socket, from, text, at \\ nil) do
    booking = socket.assigns.booking
    message = %{from: from, text: text, at: at || "7:02 AM", ai?: from == :ai}
    assign(socket, :booking, %{booking | chat: booking.chat ++ [message]})
  end

  defp ai_guard(message) do
    phone? =
      Regex.match?(~r/(\+?254|0)[\s\-]?(7|1)\d{2}[\s\-]?\d{3}[\s\-]?\d{3}/, message) or
        Regex.match?(~r/\b0(7|1)\d{8}\b/, message) or
        Regex.match?(~r/\bpochi\b/i, message)

    sanitized =
      message
      |> then(
        &Regex.replace(
          ~r/(\+?254|0)[\s\-]?(7|1)\d{2}[\s\-]?\d{3}[\s\-]?\d{3}/,
          &1,
          "[number hidden until PIN verified]"
        )
      )
      |> then(&Regex.replace(~r/\bpochi\b/i, &1, "[payment detail hidden]"))

    {sanitized, phone?}
  end

  # ---------------------------------------------------------------------------
  # AI commute parser (deterministic local mock)
  # ---------------------------------------------------------------------------

  defp parse_commute(query, search) do
    down = String.downcase(query)

    origin =
      cond do
        String.contains?(down, "kahawa") -> "Kahawa Sukari"
        String.contains?(down, "githurai") -> "Githurai 45"
        String.contains?(down, "westlands") -> "Ruiru"
        String.contains?(down, "ruiru") -> "Ruiru"
        true -> search.origin
      end

    destination =
      cond do
        String.contains?(down, "westlands") -> "Westlands"
        String.contains?(down, "cbd") -> "Nairobi CBD"
        true -> search.destination
      end

    women_only = String.contains?(down, "women")
    date = if String.contains?(down, "tomorrow"), do: :tomorrow, else: :today

    seats =
      case Regex.run(~r/(\d)\s*seats?/, down) do
        [_, count] -> count |> String.to_integer() |> clamp(1, 4)
        _ -> search.passengers
      end

    time =
      case Regex.run(~r/(\d{1,2}):(\d{2})/, down) do
        [_, hour, minute] -> "#{hour}:#{minute}"
        _ -> "07:15"
      end

    parsed = %{
      origin: origin,
      destination: destination,
      date_label: if(date == :tomorrow, do: "Tomorrow", else: "Today"),
      time: time,
      seats: seats,
      women_only: women_only
    }

    {parsed,
     %{
       search
       | origin: origin,
         destination: destination,
         date: date,
         passengers: seats,
         women_only: women_only
     }}
  end

  # ---------------------------------------------------------------------------
  # Template helpers
  # ---------------------------------------------------------------------------

  def active_tab(:explore), do: :explore
  def active_tab(:seats), do: :explore
  def active_tab(:ride), do: :ride
  def active_tab(:create), do: :drive
  def active_tab(:drive), do: :drive
  def active_tab(:wallet), do: :wallet
  def active_tab(_screen), do: :home

  def money(amount) when is_integer(amount) do
    amount |> Integer.to_string() |> group_digits()
  end

  def money(amount) when is_float(amount), do: money(round(amount))
  def money(amount), do: amount

  def date_label(:tomorrow), do: "Tomorrow"
  def date_label(:pick), do: "Pick a date"
  def date_label(_date), do: "Today"

  def time_label(time), do: format_time(time)

  def format_km(km) when is_integer(km), do: Integer.to_string(km)
  def format_km(km), do: to_string(km)

  defp group_digits(value) do
    value
    |> String.reverse()
    |> String.graphemes()
    |> Enum.chunk_every(3)
    |> Enum.map_join(",", &Enum.join/1)
    |> String.reverse()
  end

  def first_name(name) when is_binary(name), do: name |> String.split(" ") |> List.first()

  def initials(name) when is_binary(name) do
    name
    |> String.split(" ", trim: true)
    |> Enum.take(2)
    |> Enum.map_join("", &String.first/1)
  end

  def open_seats(%{layout: :hatch}), do: ["front_left", "rear_left", "rear_right"]
  def open_seats(_trip), do: ["front_left", "rear_left", "rear_middle", "rear_right"]

  def booked_seats("brian"), do: ["rear_middle"]
  def booked_seats("faith"), do: ["rear_left"]
  def booked_seats("kevin"), do: ["rear_left", "rear_middle", "rear_right"]
  def booked_seats(_trip), do: []

  def layout_seats(:hatch), do: ["front_left", "rear_left", "rear_right"]
  def layout_seats(_layout), do: ["front_left", "rear_left", "rear_middle", "rear_right"]

  def layout_label(:hatch), do: "hatchback"
  def layout_label(_layout), do: "sedan"

  def stage_fee, do: @stage_fee
  def driver_fee, do: @driver_fee

  def ride_status_label(:pending), do: "Waiting"
  def ride_status_label(:accepted), do: "Accepted"
  def ride_status_label(:in_transit), do: "In transit"
  def ride_status_label(:declined), do: "Declined"
  def ride_status_label(_status), do: "Preview"

  def ride_status_tone(:pending), do: :warning
  def ride_status_tone(:accepted), do: :cyan
  def ride_status_tone(:in_transit), do: :success
  def ride_status_tone(_status), do: :neutral

  def request_label(:pending), do: "Respond"
  def request_label(:accepted), do: "Meet traveler"
  def request_label(:in_transit), do: "Trip live"
  def request_label(:expired), do: "Expired"
  def request_label(_state), do: "Closed"

  def format_time("07:15"), do: "7:15 AM"
  def format_time("05:40"), do: "5:40 PM"
  def format_time(time), do: time

  defp clamp(value, min, max), do: value |> max(min) |> min(max)

  defp value_or(nil, default), do: default
  defp value_or("", default), do: default
  defp value_or(value, _default), do: value

  defp create_form(create) do
    to_form(
      %{
        "origin" => create.origin,
        "destination" => create.destination,
        "departure" => create.departure,
        "price" => create.price
      },
      as: :create
    )
  end
end
