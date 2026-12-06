defmodule VirtualStageWeb.SettingsLive.Index do
  @moduledoc """
  Commuter settings: profile + vibes, Lipa na Pochi number, vehicle summary,
  Web Push notifications and sign out.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Accounts, Transit, Verifications}
  alias VirtualStage.Accounts.User
  alias VirtualStage.Transit.Vehicle
  alias VirtualStageWeb.PreviewComponents, as: PC

  @vibe_tags ["Quiet Ride", "Chatty", "Music On", "AC On", "No Smoking"]

  def mount(_params, _session, socket) do
    user = socket.assigns.current_user
    vehicle = Transit.get_vehicle_for(user)
    verified_photo_url = Verifications.verified_vehicle_photo_url(user.id)

    {:ok,
     socket
     |> assign(:page_title, "Settings")
     |> assign(:user, user)
     |> assign(:vehicle, vehicle)
     |> assign(:verified_photo_url, verified_photo_url)
     |> assign(:vibe_tags, @vibe_tags)
     |> assign(:selected_vibes, user.vibe_tags || [])
     |> assign(:profile_form, to_form(User.profile_changeset(user, %{}), as: :profile))
     |> assign(
       :vehicle_form,
       to_form(
         Vehicle.changeset(
           vehicle || %Vehicle{},
           if(is_nil(vehicle) and verified_photo_url,
             do: %{"car_photo_url" => verified_photo_url},
             else: %{}
           )
         ),
         as: :vehicle
       )
     )
     |> assign(:editing_name, false)
     |> assign(:delete_data_confirm, false)
     |> assign(:vapid_public_key, VirtualStage.Services.Push.public_key())
     |> assign(:push_enabled, not is_nil(user.push_subscription))
     |> assign(:error, nil)}
  end

  def handle_event("toggle_vibe", %{"vibe" => vibe}, socket) do
    selected =
      if vibe in socket.assigns.selected_vibes do
        List.delete(socket.assigns.selected_vibes, vibe)
      else
        socket.assigns.selected_vibes ++ [vibe]
      end

    {:noreply, assign(socket, :selected_vibes, selected)}
  end

  def handle_event("start_name_edit", _params, socket) do
    {:noreply, assign(socket, :editing_name, true)}
  end

  def handle_event("cancel_name_edit", _params, socket) do
    {:noreply, assign(socket, :editing_name, false)}
  end

  def handle_event("save_name", %{"full_name" => full_name}, socket) do
    case Accounts.update_profile(socket.assigns.user, %{"full_name" => full_name}) do
      {:ok, user} ->
        {:noreply,
         socket
         |> assign(:user, user)
         |> assign(:profile_form, to_form(User.profile_changeset(user, %{}), as: :profile))
         |> assign(:editing_name, false)
         |> put_flash(:info, "Name updated.")}

      {:error, _changeset} ->
        {:noreply, put_flash(socket, :error, "Name cannot be blank.")}
    end
  end

  def handle_event("save_profile", %{"profile" => params}, socket) do
    params =
      if socket.assigns.role == "driver" do
        params
      else
        Map.drop(params, ["pochi_phone_number"])
      end

    params = Map.put(params, "vibe_tags", socket.assigns.selected_vibes)

    case Accounts.update_profile(socket.assigns.user, params) do
      {:ok, user} ->
        {:noreply,
         socket
         |> assign(:user, user)
         |> put_flash(:info, "Profile updated.")}

      {:error, changeset} ->
        {:noreply, assign(socket, :profile_form, to_form(changeset, as: :profile))}
    end
  end

  def handle_event("save_vehicle", %{"vehicle" => params}, socket) do
    params =
      if socket.assigns[:verified_photo_url],
        do: Map.put(params, "car_photo_url", socket.assigns.verified_photo_url),
        else: params

    result =
      case socket.assigns.vehicle do
        nil -> Transit.create_vehicle(socket.assigns.user, params)
        vehicle -> Transit.update_vehicle(vehicle, params)
      end

    case result do
      {:ok, vehicle} ->
        {:noreply,
         socket
         |> assign(:vehicle, vehicle)
         |> put_flash(:info, "Vehicle updated.")}

      {:error, changeset} ->
        {:noreply, assign(socket, :vehicle_form, to_form(changeset, as: :vehicle))}
    end
  end

  def handle_event("ask_delete_data", _params, socket) do
    {:noreply, assign(socket, :delete_data_confirm, true)}
  end

  def handle_event("cancel_delete_data", _params, socket) do
    {:noreply, assign(socket, :delete_data_confirm, false)}
  end

  def handle_event("delete_verification_data", _params, socket) do
    user = socket.assigns.user

    case Verifications.delete_docs_for_user(user.id) do
      {:ok, _deleted, _user} ->
        {:noreply,
         socket
         |> assign(:delete_data_confirm, false)
         |> put_flash(
           :info,
           "Your verification documents were deleted. Re-verify before driving again."
         )
         |> push_navigate(to: "/driver/verify")}

      {:error, _reason} ->
        {:noreply,
         socket
         |> assign(:delete_data_confirm, false)
         |> put_flash(:error, "Could not delete your verification documents. Try again.")}
    end
  end

  def handle_event("push_subscribed", %{"endpoint" => endpoint, "keys" => keys}, socket) do
    case Accounts.store_push_subscription(socket.assigns.user, %{
           "endpoint" => endpoint,
           "keys" => keys
         }) do
      {:ok, user} ->
        {:noreply,
         socket
         |> assign(:user, user)
         |> assign(:push_enabled, true)
         |> put_flash(:info, "Push notifications are on for matches and PIN alerts.")}

      _ ->
        {:noreply, put_flash(socket, :error, "Could not save the push subscription.")}
    end
  end

  def handle_event("push_denied", _params, socket) do
    {:noreply, put_flash(socket, :error, "Notifications were blocked in the browser.")}
  end

  def handle_event("push_unavailable", _params, socket) do
    {:noreply, put_flash(socket, :error, "Push is not available on this browser.")}
  end

  def handle_event("push_failed", _params, socket) do
    {:noreply, put_flash(socket, :error, "Could not enable push notifications.")}
  end

  def handle_event("goto", %{"screen" => screen}, socket) do
    {:noreply, push_navigate(socket, to: nav_path(screen, socket.assigns.user))}
  end

  defp nav_path("wallet", _), do: "/wallet"
  defp nav_path("drive", _), do: "/driver"

  defp nav_path("ride", user) do
    case Transit.current_booking_for(user) do
      nil -> "/explore"
      booking -> "/rides/#{booking.id}"
    end
  end

  defp nav_path(_, _), do: "/explore"

  def render(assigns) do
    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:my-6 lg:min-h-[calc(100dvh-4rem)] lg:max-w-[880px] lg:overflow-hidden lg:rounded-[28px] lg:shadow-lg">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />
      <div class="rounded-b-[32px] bg-brand-cyan px-6 pt-6 pb-8 text-white shadow-sm">
        <div class="mt-4 flex items-center gap-4">
          <PC.avatar
            initials={VirtualStageWeb.ViewModels.initials(@user.full_name)}
            tone={VirtualStageWeb.ViewModels.tone_for(@user.id)}
            size="lg"
            ring
          />
          <div class="min-w-0">
            <div class="flex flex-wrap items-center gap-x-2 gap-y-1">
              <h1 class="font-display text-xl font-extrabold">{@user.full_name}</h1>

              <button
                :if={!@editing_name}
                id="start-name-edit"
                type="button"
                phx-click="start_name_edit"
                class="rounded-full bg-white/20 px-2.5 py-1 text-[11px] font-semibold text-white ring-1 ring-white/30 transition hover:bg-white/30"
              >
                Edit name
              </button>
            </div>

            <p class="text-xs text-white/80">
              {@user.phone_number} - {if @user.kyc_status == :verified,
                do: "Verified",
                else: "Unverified"}
            </p>

            <a
              href="/notifications"
              class="mt-2 inline-flex min-h-8 items-center gap-1.5 rounded-full bg-white/15 px-3 text-[11px] font-semibold text-white ring-1 ring-white/25"
            >
              <.icon name="hero-bell" class="size-3.5" /> Alerts
            </a>

            <VirtualStageWeb.UiComponents.eco_badge
              user={@user}
              class="mt-2 bg-white/20 text-white ring-white/30"
            />
            <form
              :if={@editing_name}
              id="name-edit-form"
              phx-submit="save_name"
              class="mt-3 flex flex-wrap items-center gap-2"
            >
              <input
                type="text"
                name="full_name"
                value={@user.full_name}
                required
                aria-label="Your name"
                class="min-h-10 min-w-0 flex-1 rounded-xl border-0 bg-white px-3 text-sm font-semibold text-brand-slate shadow-sm focus:ring-2 focus:ring-white/60"
              />
              <button
                type="submit"
                phx-disable-with="Saving..."
                class="min-h-10 rounded-xl bg-white px-3 text-xs font-semibold text-brand-slate shadow-sm"
              >
                Save
              </button>

              <button
                type="button"
                phx-click="cancel_name_edit"
                class="min-h-10 rounded-xl bg-white/15 px-3 text-xs font-semibold text-white ring-1 ring-white/25"
              >
                Cancel
              </button>
            </form>
          </div>
        </div>
      </div>

      <div class="-mt-4 flex-1 rounded-t-[32px] bg-white px-5 pt-6 pb-28">
        <section :if={@role == "driver"} id="account-hub" class="mb-5">
          <h2 class="font-display text-base font-bold text-brand-slate">Account</h2>

          <div class="mt-2 grid grid-cols-2 gap-2">
            <.link
              navigate="/wallet"
              class="rounded-2xl bg-app-mist p-3 ring-1 ring-slate-100 transition hover:bg-white"
            >
              <p class="text-[10px] font-semibold tracking-wide text-muted uppercase">Wallet</p>

              <p class="mt-1 font-display text-lg font-bold text-brand-slate">
                {VirtualStageWeb.ViewModels.money(@user.wallet_balance_kes)} KES
              </p>

              <p class="mt-0.5 text-[10px] text-muted">Top up and view transactions</p>
            </.link>

            <.link
              navigate="/driver/history"
              class="rounded-2xl bg-app-mist p-3 ring-1 ring-slate-100 transition hover:bg-white"
            >
              <p class="text-[10px] font-semibold tracking-wide text-muted uppercase">Trips</p>

              <p class="mt-1 font-display text-lg font-bold text-brand-slate">History</p>

              <p class="mt-0.5 text-[10px] text-muted">Receipts and stage fees</p>
            </.link>

            <.link
              navigate="/notifications"
              class="rounded-2xl bg-app-mist p-3 ring-1 ring-slate-100 transition hover:bg-white"
            >
              <p class="text-[10px] font-semibold tracking-wide text-muted uppercase">Updates</p>

              <p class="mt-1 font-display text-lg font-bold text-brand-slate">Notifications</p>

              <p class="mt-0.5 text-[10px] text-muted">Preferences and route alerts</p>
            </.link>

            <.link
              navigate="/auth/role?role=traveler"
              class="rounded-2xl bg-app-mist p-3 ring-1 ring-slate-100 transition hover:bg-white"
            >
              <p class="text-[10px] font-semibold tracking-wide text-muted uppercase">View</p>

              <p class="mt-1 font-display text-lg font-bold text-brand-slate">Rider mode</p>

              <p class="mt-0.5 text-[10px] text-muted">Switch to rider view</p>
            </.link>
          </div>
        </section>

        <details
          id="settings-profile-card"
          open={@role != "driver"}
          class="group rounded-3xl bg-white p-4 ring-1 ring-slate-100"
        >
          <summary class="flex cursor-pointer list-none items-center justify-between gap-3 [&::-webkit-details-marker]:hidden">
            <span class="flex items-center gap-2">
              <.icon name="hero-user-circle" class="size-4 text-brand-cyan-deep" />
              <h2 class="font-display text-base font-bold text-brand-slate">Profile</h2>
            </span>

            <span class="flex shrink-0 items-center gap-1 text-[11px] font-semibold text-muted">
              Tap to edit
              <.icon name="hero-chevron-down" class="size-4 transition group-open:rotate-180" />
            </span>
          </summary>

          <.form
            for={@profile_form}
            id="settings-profile-form"
            phx-submit="save_profile"
            class="mt-3 space-y-3"
          >
            <.input field={@profile_form[:full_name]} label="Full name" />
            <div :if={@role == "driver"}>
              <label for="settings-pochi" class="mb-1.5 block text-xs font-semibold text-brand-slate">
                Lipa na Pochi number
              </label>

              <input
                id="settings-pochi"
                type="tel"
                name="profile[pochi_phone_number]"
                value={@profile_form[:pochi_phone_number].value}
                inputmode="numeric"
                placeholder="+254 712 345 678"
                class="min-h-12 w-full rounded-2xl border border-slate-200 bg-app-mist px-4 text-base font-semibold text-brand-slate focus:border-brand-cyan focus:ring-0"
              />
              <p class="mt-1 text-xs text-muted">Where travelers send your fuel share.</p>
            </div>

            <div>
              <p class="mb-2 text-xs font-semibold text-brand-slate">Commuter vibes</p>

              <div class="flex flex-wrap gap-2">
                <%= for vibe <- @vibe_tags do %>
                  <button
                    type="button"
                    phx-click="toggle_vibe"
                    phx-value-vibe={vibe}
                    class={[
                      "min-h-10 rounded-full px-3.5 text-xs font-semibold ring-1 transition",
                      if(vibe in @selected_vibes,
                        do: "bg-brand-cyan text-white ring-brand-cyan",
                        else: "bg-app-mist text-brand-slate ring-slate-200"
                      )
                    ]}
                  >
                    {vibe}
                  </button>
                <% end %>
              </div>
            </div>

            <button
              type="submit"
              phx-disable-with="Saving..."
              class="min-h-12 w-full rounded-full bg-brand-slate py-3 text-sm font-semibold text-white"
            >
              Save profile
            </button>
          </.form>
        </details>

        <details
          :if={@role == "driver"}
          id="settings-vehicle-card"
          class="group mt-6 rounded-3xl bg-white p-4 ring-1 ring-slate-100"
        >
          <summary class="flex cursor-pointer list-none items-center justify-between gap-3 [&::-webkit-details-marker]:hidden">
            <span class="flex items-center gap-2">
              <.icon name="hero-car" class="size-4 text-brand-cyan-deep" />
              <h2 class="font-display text-base font-bold text-brand-slate">Vehicle</h2>
            </span>

            <span class="flex shrink-0 items-center gap-2">
              <span class="rounded-full bg-app-mist px-2.5 py-1 text-xs text-muted">
                {if @vehicle, do: "Registered", else: "Optional"}
              </span>

              <.icon
                name="hero-chevron-down"
                class="size-4 text-muted transition group-open:rotate-180"
              />
            </span>
          </summary>

          <.form
            for={@vehicle_form}
            id="settings-vehicle-form"
            phx-submit="save_vehicle"
            class="mt-3 space-y-3"
          >
            <.input field={@vehicle_form[:make_model]} label="Make & model" placeholder="Toyota Axio" />
            <div class="grid grid-cols-2 gap-3">
              <.input field={@vehicle_form[:color]} label="Colour" placeholder="Silver" />
              <.input
                field={@vehicle_form[:license_plate]}
                label="Number plate"
                placeholder="KDA 123X"
              />
            </div>

            <div :if={@verified_photo_url} class="rounded-2xl bg-app-mist p-3 ring-1 ring-slate-200">
              <p class="text-xs font-semibold text-brand-slate">Car photo</p>

              <img
                src={@verified_photo_url}
                alt="Car photo from driver verification"
                class="mt-2 h-28 w-full rounded-xl object-cover ring-1 ring-slate-200"
              /> <input type="hidden" name="vehicle[car_photo_url]" value={@verified_photo_url} />
              <p class="mt-1.5 text-[10px] text-muted">
                AI-selected from your driver verification - this photo is used on your stage cards.
              </p>
            </div>

            <.input
              :if={is_nil(@verified_photo_url)}
              field={@vehicle_form[:car_photo_url]}
              label="Car photo URL"
              placeholder="/images/logo.svg"
            />
            <.input
              field={@vehicle_form[:max_seats]}
              label="Seats (1-4)"
              type="number"
              min="1"
              max="4"
            />
            <button
              type="submit"
              class="min-h-12 w-full rounded-full bg-brand-slate py-3 text-sm font-semibold text-white"
            >
              Save vehicle
            </button>
          </.form>
        </details>

        <section class="mt-6">
          <h2 class="font-display text-base font-bold text-brand-slate">Notifications</h2>

          <div class="mt-2 flex items-center justify-between rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100">
            <div>
              <p class="text-sm font-semibold text-brand-slate">Match & PIN alerts</p>

              <p class="text-xs text-muted">Web push, SMS fallback when the app is closed.</p>
            </div>

            <button
              id="push-subscribe"
              type="button"
              phx-hook="PushSubscribe"
              data-vapid-public-key={@vapid_public_key}
              class={[
                "min-h-11 rounded-full px-4 text-xs font-semibold ring-1",
                if(@push_enabled,
                  do: "bg-emerald-50 text-emerald-700 ring-emerald-200",
                  else: "bg-white text-brand-slate ring-slate-200"
                )
              ]}
            >
              {if @push_enabled, do: "Enabled", else: "Enable"}
            </button>
          </div>
        </section>

        <section class="mt-6">
          <.link
            navigate="/verify"
            class="flex min-h-12 items-center justify-between rounded-2xl bg-app-mist px-4 text-sm font-semibold text-brand-slate ring-1 ring-slate-100"
          >
            <span class="flex items-center gap-2">
              <.icon name="hero-identification" class="size-4 text-brand-cyan-deep" />
              Selfie verification
              <span :if={@role == "traveler"} class="text-[11px] font-normal text-muted">optional</span>
            </span>
            <span class="text-xs text-muted">{@user.kyc_status}</span>
          </.link>
        </section>

        <details
          :if={@role == "driver"}
          id="settings-delete-data-card"
          class="group mt-6 rounded-3xl border border-rose-200 bg-rose-50/60 p-4"
        >
          <summary class="flex cursor-pointer list-none items-center justify-between gap-3 [&::-webkit-details-marker]:hidden">
            <span class="flex items-center gap-2">
              <.icon name="hero-trash" class="size-4 text-rose-700" />
              <h2 class="font-display text-base font-bold text-rose-900">
                Delete verification data
              </h2>
            </span>

            <span class="flex shrink-0 items-center gap-1 text-[11px] font-semibold text-rose-700">
              Tap to manage
              <.icon name="hero-chevron-down" class="size-4 transition group-open:rotate-180" />
            </span>
          </summary>

          <p class="mt-3 text-xs leading-relaxed text-rose-800/80">
            Removes your ID front and rear, selfie, car/plate and liveness documents, and resets
            your verified badge. Your profile and vehicle stay, but you must complete verification
            again before driving.
          </p>

          <button
            :if={!@delete_data_confirm}
            id="delete-verification-data"
            type="button"
            phx-click="ask_delete_data"
            class="mt-3 inline-flex min-h-10 items-center gap-2 rounded-full bg-white px-4 text-xs font-bold text-rose-700 ring-1 ring-rose-200 transition hover:bg-rose-100"
          >
            <.icon name="hero-trash" class="size-4" /> Delete verification data
          </button>

          <div :if={@delete_data_confirm} class="mt-3 rounded-2xl bg-white p-3 ring-1 ring-rose-200">
            <p class="text-xs font-semibold text-rose-800">
              This permanently deletes your uploaded verification documents. Continue?
            </p>

            <div class="mt-3 flex flex-wrap gap-2">
              <button
                type="button"
                phx-click="cancel_delete_data"
                class="min-h-9 rounded-full bg-app-mist px-4 text-xs font-semibold text-brand-slate ring-1 ring-slate-200"
              >
                Cancel
              </button>

              <button
                id="confirm-delete-verification-data"
                type="button"
                phx-click="delete_verification_data"
                phx-disable-with="Deleting..."
                class="min-h-9 rounded-full bg-rose-600 px-4 text-xs font-bold text-white"
              >
                Yes, delete my documents
              </button>
            </div>
          </div>
        </details>

        <a
          href="/logout"
          id="logout-button"
          class="relative z-50 mt-6 block min-h-12 rounded-full bg-white py-3 text-center text-sm font-semibold text-rose-600 ring-1 ring-slate-200"
        >
          Sign out
        </a>
      </div>

      <PC.bottom_nav
        active={if(to_string(@role) == "driver", do: :account, else: :home)}
        role={@role}
        badges={Transit.driver_nav_badges(@user)}
      />
    </div>
    """
  end
end
