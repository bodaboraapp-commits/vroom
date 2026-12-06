defmodule VirtualStageWeb.DriverLive.Dashboard do
  @moduledoc """
  Driver console: incoming match requests (free to accept), the
  active rides list and the published virtual stages.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Accounts, Transit}
  alias VirtualStageWeb.PreviewComponents, as: PC

  def mount(_params, _session, socket) do
    user = socket.assigns.current_user

    if connected?(socket) do
      Transit.subscribe_driver(user.id)
      Phoenix.PubSub.subscribe(VirtualStage.PubSub, "driver_verification:#{user.id}")
    end

    {:ok,
     socket
     |> assign(:page_title, "Driver dashboard")
     |> assign(:user, user)
     |> assign(:ready?, Accounts.driver_ready?(user))
     |> assign(:pending_accept, nil)
     |> assign(:confirm_stage, nil)
     |> reload()}
  end

  def handle_event("accept", %{"booking-id" => booking_id}, socket) do
    case Transit.accept_booking(socket.assigns.user, booking_id) do
      {:ok, booking} ->
        {:noreply,
         socket
         |> assign(:pending_accept, nil)
         |> reload()
         |> put_flash(
           :info,
           "Match confirmed. Share the handshake PIN at #{booking.trip.origin_name}."
         )
         |> push_navigate(to: "/rides/#{booking.id}")}

      {:error, :seat_taken} ->
        {:noreply,
         socket |> reload() |> put_flash(:error, "A seat was taken. The request is now void.")}

      {:error, reason} ->
        {:noreply,
         socket |> reload() |> put_flash(:error, "Could not accept: #{inspect(reason)}")}
    end
  end

  def handle_event("decline", %{"booking-id" => booking_id}, socket) do
    case Transit.decline_booking(socket.assigns.user, booking_id) do
      {:ok, _booking} ->
        {:noreply,
         socket
         |> reload()
         |> put_flash(:info, "Declined. The traveler's stage fee was refunded automatically.")}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, "Could not decline: #{inspect(reason)}")}
    end
  end

  def handle_event("ask_stage_action", %{"id" => id, "action" => action}, socket)
      when action in ["close", "cancel"] do
    {:noreply, assign(socket, :confirm_stage, %{id: id, action: action})}
  end

  def handle_event("dismiss_stage_action", _params, socket) do
    {:noreply, assign(socket, :confirm_stage, nil)}
  end

  def handle_event("close_stage", %{"id" => id}, socket) do
    case Transit.close_stage(socket.assigns.user, id) do
      {:ok, _trip} ->
        {:noreply,
         socket
         |> assign(:confirm_stage, nil)
         |> reload()
         |> put_flash(:info, "Stage closed. Existing matches stay active; new requests are off.")}

      {:error, reason} ->
        {:noreply,
         socket
         |> assign(:confirm_stage, nil)
         |> reload()
         |> put_flash(:error, stage_error(reason))}
    end
  end

  def handle_event("cancel_stage", %{"id" => id}, socket) do
    case Transit.cancel_stage(socket.assigns.user, id) do
      {:ok, _trip} ->
        {:noreply,
         socket
         |> assign(:confirm_stage, nil)
         |> reload()
         |> put_flash(:info, "Stage cancelled. Pending riders were released and refunded.")}

      {:error, reason} ->
        {:noreply,
         socket
         |> assign(:confirm_stage, nil)
         |> reload()
         |> put_flash(:error, stage_error(reason))}
    end
  end

  def handle_event("goto", %{"screen" => screen}, socket) do
    {:noreply, push_navigate(socket, to: nav_path(screen, socket.assigns.user))}
  end

  def handle_info({:verification_status, :reset, _verification}, socket) do
    {:noreply,
     socket
     |> put_flash(:info, "Your driver verification was reset. Please submit it again.")
     |> push_navigate(to: "/driver/verify")}
  end

  def handle_info({event, _booking}, socket)
      when event in [:new_booking_request, :booking_accepted, :booking_declined] do
    {:noreply, reload(socket)}
  end

  def handle_info({:stage_updated, _trip}, socket), do: {:noreply, reload(socket)}
  def handle_info({:trip_activated, _trip}, socket), do: {:noreply, reload(socket)}

  def handle_info({:wallet_updated, _user_id}, socket) do
    {:noreply, socket}
  end

  defp reload(socket) do
    user = socket.assigns.user

    socket
    |> assign(:pending, Transit.pending_requests_for(user))
    |> assign(:active_rides, Transit.list_bookings_for_driver(user))
    |> assign(:trips, Transit.list_trips_for_driver(user))
    |> assign(:completed_count, Transit.completed_rides_for_driver(user))
    |> assign(:wallet, user.wallet_balance_kes)
    |> assign(:credits, user.free_driver_credits)
  end

  defp setup_path(user) do
    cond do
      user.kyc_status != :verified ->
        "/driver/verify"

      is_nil(Transit.get_vehicle_for(user)) or is_nil(user.pochi_phone_number) ->
        "/onboarding?role=driver"

      true ->
        "/driver/create"
    end
  end

  defp nav_path("drive", _), do: "/driver"
  defp nav_path("wallet", _), do: "/wallet"

  defp nav_path("ride", user) do
    case Transit.current_booking_for(user) do
      nil -> "/explore"
      booking -> "/rides/#{booking.id}"
    end
  end

  defp nav_path(_, _), do: "/explore"

  def render(assigns) do
    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:grid lg:min-h-[calc(100dvh-4rem)] lg:max-w-[1440px] lg:grid-cols-[380px_minmax(0,1fr)] lg:items-start lg:gap-6 lg:bg-transparent lg:p-6">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />
      <div class="rounded-b-[32px] bg-brand-cyan px-6 pt-6 pb-8 text-white shadow-sm lg:sticky lg:top-20 lg:col-start-1 lg:row-span-2 lg:max-h-[calc(100dvh-6rem)] lg:overflow-y-auto lg:rounded-[28px] lg:shadow-lg">
        <div class="mt-4 flex items-start justify-between">
          <div>
            <p class="text-xs font-semibold tracking-[0.16em] text-white/70 uppercase">
              Driver console
            </p>
            
            <h1 class="mt-1 font-display text-2xl font-extrabold">
              {first_name(@user.full_name)}'s stages
            </h1>
          </div>
          
          <.link
            navigate={setup_path(@user)}
            class="rounded-full bg-white px-3 py-2 text-xs font-bold text-brand-cyan-deep"
          >
            {if @ready?, do: "+ New stage", else: "Complete setup"}
          </.link>
        </div>
        
        <div class="mt-4 grid grid-cols-3 gap-2">
          <div class="rounded-2xl bg-white/15 px-3 py-2.5">
            <p class="text-xs text-white/70">Wallet</p>
            
            <p class="font-display text-lg font-bold tabular-nums">{@wallet} KES</p>
          </div>
          
          <div class="rounded-2xl bg-white/15 px-3 py-2.5">
            <p class="text-xs text-white/70">Free matches</p>
            
            <p class="font-display text-lg font-bold tabular-nums">{@credits}</p>
          </div>
          
          <div class="rounded-2xl bg-white/15 px-3 py-2.5">
            <p class="text-xs text-white/70">Completed</p>
            
            <p class="font-display text-lg font-bold tabular-nums">{@completed_count}</p>
          </div>
        </div>
      </div>
      
      <div class="-mt-4 flex-1 rounded-t-[32px] bg-white px-5 pt-6 pb-28 lg:col-start-2 lg:row-start-1 lg:mx-auto lg:mt-0 lg:w-full lg:max-w-[860px] lg:rounded-[28px] lg:px-7 lg:pt-7 lg:shadow-lg">
        <div
          :if={!@ready?}
          class="mb-4 rounded-2xl bg-amber-50 p-4 text-sm text-amber-800 ring-1 ring-amber-200"
        >
          Finish driver setup (selfie verification, vehicle and Pochi number) to
          accept matches.
          <.link
            navigate={
              if @user.kyc_status != :verified,
                do: "/driver/verify",
                else: "/onboarding?role=driver"
            }
            class="font-semibold underline"
          >
            Complete setup
          </.link>
        </div>
        
        <section>
          <div class="flex items-center justify-between">
            <h2 class="font-display text-base font-bold text-brand-slate">Match requests</h2>
            
            <span class="rounded-full bg-brand-cyan-soft px-2.5 py-1 text-xs font-semibold text-brand-cyan-deep">
              {length(@pending)} waiting
            </span>
          </div>
          
          <div
            :if={@pending == []}
            class="mt-3 rounded-2xl bg-app-mist p-4 text-sm text-muted ring-1 ring-slate-100"
          >
            No requests yet. Share your stage link on WhatsApp to fill seats.
          </div>
          
          <div :if={@pending != []} class="mt-3 space-y-3">
            <article
              :for={booking <- @pending}
              id={"request-#{booking.id}"}
              class="rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100"
            >
              <div class="flex items-start justify-between gap-3">
                <div class="flex items-center gap-3">
                  <PC.avatar
                    initials={VirtualStageWeb.ViewModels.initials(booking.traveler.full_name)}
                    tone={VirtualStageWeb.ViewModels.tone_for(booking.traveler.id)}
                  />
                  <div>
                    <p class="font-display text-sm font-bold text-brand-slate">
                      {booking.traveler.full_name}
                    </p>
                    
                    <p class="text-xs text-muted">
                      {booking.seats_booked} seat(s) - {Enum.join(booking.selected_seats, ", ")}
                    </p>
                    
                    <p class="mt-0.5 text-xs text-muted">
                      {booking.trip.origin_name} -> {booking.trip.destination_name}
                    </p>
                  </div>
                </div>
                
                <p class="rounded-full bg-white px-2.5 py-1 text-xs font-semibold text-brand-slate ring-1 ring-slate-200">
                  {VirtualStageWeb.ViewModels.time_hhmm(booking.trip.departure_time)}
                </p>
              </div>
              
              <div class="mt-3 flex gap-2">
                <button
                  type="button"
                  phx-click="accept"
                  phx-value-booking-id={booking.id}
                  phx-disable-with="Accepting..."
                  class="min-h-11 flex-1 rounded-full bg-brand-slate py-2.5 text-sm font-semibold text-white"
                >
                  Accept request
                </button>
                
                <button
                  type="button"
                  phx-click="decline"
                  phx-value-booking-id={booking.id}
                  class="min-h-11 rounded-full bg-white px-4 py-2.5 text-sm font-semibold text-rose-600 ring-1 ring-slate-200"
                >
                  Decline
                </button>
              </div>
            </article>
          </div>
        </section>
        
        <section class="mt-6">
          <h2 class="font-display text-base font-bold text-brand-slate">Active rides</h2>
          
          <div
            :if={@active_rides == []}
            class="mt-3 rounded-2xl bg-app-mist p-4 text-sm text-muted ring-1 ring-slate-100"
          >
            Nothing on the road right now.
          </div>
          
          <div :if={@active_rides != []} class="mt-3 space-y-2">
            <a
              :for={booking <- @active_rides}
              href={"/rides/#{booking.id}"}
              class="flex items-center justify-between rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100"
            >
              <div>
                <p class="font-display text-sm font-bold text-brand-slate">
                  {booking.traveler.full_name}
                </p>
                
                <p class="text-xs text-muted">
                  {booking.trip.origin_name} -> {booking.trip.destination_name} booking.status
                  )}
                </p>
              </div>
               <.icon name="hero-chevron-right" class="size-4 text-slate-400" />
            </a>
          </div>
        </section>
        
        <section class="mt-6">
          <h2 class="font-display text-base font-bold text-brand-slate">Published stages</h2>
          
          <div
            :if={@trips == []}
            class="mt-3 rounded-2xl bg-app-mist p-4 text-sm text-muted ring-1 ring-slate-100"
          >
            You have not published a virtual stage yet. <.link
              navigate="/driver/create"
              class="font-semibold text-brand-slate underline"
            >Create one</.link>.
          </div>
          
          <div :if={@trips != []} class="mt-3 space-y-2">
            <article :for={trip <- @trips} class="rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100">
              <div class="flex items-start justify-between">
                <div>
                  <p class="font-display text-sm font-bold text-brand-slate">
                    {trip.origin_name} -> {trip.destination_name}
                  </p>
                  
                  <p class="text-xs text-muted">
                    {VirtualStageWeb.ViewModels.time_hhmm(trip.departure_time)} - {trip.available_seats}/{trip.total_seats} seats open
                  </p>
                </div>
                
                <span class="rounded-full bg-white px-2.5 py-1 text-xs font-semibold text-brand-slate ring-1 ring-slate-200">
                  {status_label(trip.status)}
                </span>
              </div>
              
              <div class="mt-2 flex flex-wrap items-center gap-3 text-xs">
                <a href={"/trip/#{trip.id}"} class="font-semibold text-brand-cyan-deep">Share preview</a>
                <span class="text-muted">{trip.fuel_share_price_kes} KES / seat</span>
              </div>
              
              <div
                :if={trip.status in [:pending_activation, :open, :full, :closed]}
                class="mt-3 flex flex-wrap gap-2 border-t border-slate-200/70 pt-3"
              >
                <.link
                  :if={trip.status == :pending_activation}
                  navigate={"/driver/trips/#{trip.id}/activate"}
                  id={"activate-stage-#{trip.id}"}
                  class="inline-flex min-h-9 items-center justify-center rounded-full bg-amber-600 px-4 text-[11px] font-bold text-white leading-none"
                >
                  Activate stage
                </.link>
                
                <.link
                  navigate={"/driver/trips/#{trip.id}/edit"}
                  class="inline-flex min-h-9 items-center justify-center rounded-full bg-white px-4 text-[11px] font-semibold text-brand-slate ring-1 ring-slate-200 leading-none"
                >
                  Edit stage
                </.link>
                
                <button
                  :if={trip.status in [:pending_activation, :open, :full]}
                  type="button"
                  phx-click="ask_stage_action"
                  phx-value-id={trip.id}
                  phx-value-action="close"
                  class="inline-flex min-h-9 items-center justify-center rounded-full bg-white px-4 text-[11px] font-semibold text-amber-700 ring-1 ring-amber-200 leading-none"
                >
                  Close stage
                </button>
                
                <button
                  :if={trip.status in [:pending_activation, :open, :full, :closed]}
                  type="button"
                  phx-click="ask_stage_action"
                  phx-value-id={trip.id}
                  phx-value-action="cancel"
                  class="inline-flex min-h-9 items-center justify-center rounded-full bg-white px-4 text-[11px] font-semibold text-rose-700 ring-1 ring-rose-200 leading-none"
                >
                  Cancel stage
                </button>
              </div>
              
              <div
                :if={@confirm_stage && @confirm_stage.id == trip.id}
                class="mt-3 rounded-2xl bg-white p-3 text-xs ring-1 ring-slate-200"
              >
                <p class="font-semibold text-brand-slate">
                  {if @confirm_stage.action == "close",
                    do: "Stop new rider requests on this stage? Existing matches stay active.",
                    else:
                      "Cancel this stage? Pending riders will be released; paid matchmaking fees are refunded."}
                </p>
                
                <div class="mt-3 flex gap-2">
                  <button
                    type="button"
                    phx-click="dismiss_stage_action"
                    class="min-h-9 rounded-full bg-app-mist px-3 font-semibold text-brand-slate ring-1 ring-slate-200"
                  >
                    Keep stage
                  </button>
                  
                  <button
                    type="button"
                    phx-click={
                      if @confirm_stage.action == "close", do: "close_stage", else: "cancel_stage"
                    }
                    phx-value-id={trip.id}
                    phx-disable-with="Saving..."
                    class={[
                      "min-h-9 rounded-full px-3 font-bold text-white",
                      @confirm_stage.action == "close" && "bg-amber-600",
                      @confirm_stage.action == "cancel" && "bg-rose-600"
                    ]}
                  >
                    {if @confirm_stage.action == "close", do: "Close stage", else: "Cancel stage"}
                  </button>
                </div>
              </div>
            </article>
          </div>
        </section>
      </div>
       <PC.bottom_nav active={:drive} role={@role} />
    </div>
    """
  end

  defp first_name(nil), do: "Driver"
  defp first_name(name), do: name |> String.split() |> List.first()

  defp status_label(:pending_activation), do: "awaiting activation"
  defp status_label(:closed), do: "closed"
  defp status_label(:expired), do: "expired"
  defp status_label(:accepted), do: "meetup pending"
  defp status_label(:in_transit), do: "on the road"
  defp status_label(:completed), do: "completed"
  defp status_label(other), do: to_string(other)

  defp stage_error(:active_rides),
    do:
      "This stage has a rider already accepted or on the road. Complete or escalate that ride first."

  defp stage_error(:has_bookings), do: "Edit is locked while riders are waiting or on board."
  defp stage_error(:invalid_status), do: "That stage can no longer be changed."
  defp stage_error(:not_authorized), do: "That stage does not belong to you."
  defp stage_error(:not_found), do: "That stage could not be found."
  defp stage_error(_reason), do: "Could not update that stage. Try again."
end
