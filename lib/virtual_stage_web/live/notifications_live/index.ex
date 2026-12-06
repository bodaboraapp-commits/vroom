defmodule VirtualStageWeb.NotificationsLive.Index do
  @moduledoc "In-app notification inbox for match, PIN, stage and trip updates."

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Accounts, Notifications}
  alias VirtualStageWeb.PreviewComponents, as: PC

  def mount(_params, _session, socket) do
    user = socket.assigns.current_user

    if connected?(socket), do: Notifications.subscribe(user.id)

    {:ok,
     socket
     |> assign(:page_title, "Notifications")
     |> assign(:user, user)
     |> assign(:unread, Notifications.unread_count(user.id))
     |> assign(:preferences, Accounts.notification_preferences(user))
     |> assign(:notifications, Notifications.list_for_user(user.id))}
  end

  def handle_event("mark_read", %{"id" => id}, socket) do
    Notifications.mark_read(socket.assigns.user.id, id)
    {:noreply, reload(socket)}
  end

  def handle_event("toggle_preference", %{"key" => key}, socket)
      when key in ["push", "sms", "route_alerts"] do
    user = socket.assigns.user
    current = Accounts.notification_preferences(user)
    value = !Map.get(current, key, true)

    case Accounts.update_notification_preferences(user, %{key => value}) do
      {:ok, updated} ->
        {:noreply,
         socket
         |> assign(:user, updated)
         |> assign(:preferences, Accounts.notification_preferences(updated))
         |> put_flash(:info, "Notification preference saved.")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not save that preference.")}
    end
  end

  def handle_event("mark_all_read", _params, socket) do
    Notifications.mark_all_read(socket.assigns.user.id)
    {:noreply, reload(socket)}
  end

  def handle_info({:notification_created, _notification}, socket), do: {:noreply, reload(socket)}
  def handle_info(:notifications_read, socket), do: {:noreply, reload(socket)}

  defp reload(socket) do
    user = socket.assigns.user

    socket
    |> assign(:unread, Notifications.unread_count(user.id))
    |> assign(:preferences, Accounts.notification_preferences(user))
    |> assign(:notifications, Notifications.list_for_user(user.id))
  end

  def render(assigns) do
    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:grid lg:min-h-[calc(100dvh-4rem)] lg:max-w-[1440px] lg:grid-cols-[380px_minmax(0,1fr)] lg:items-start lg:gap-6 lg:bg-transparent lg:p-6">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />

      <div class="rounded-b-[32px] bg-brand-cyan px-6 pt-6 pb-8 text-white shadow-sm lg:sticky lg:top-20 lg:col-start-1 lg:row-span-2 lg:max-h-[calc(100dvh-6rem)] lg:overflow-y-auto lg:rounded-[28px] lg:shadow-lg">
        <div class="mt-3 flex items-start justify-between">
          <.link
            navigate={if @user.role == :driver, do: "/driver", else: "/explore"}
            class="grid size-11 place-items-center rounded-full bg-white/20"
          >
            <.icon name="hero-arrow-left" class="size-5" />
          </.link>

          <span class="rounded-full bg-white/15 px-3 py-1.5 text-[11px] font-bold text-white">
            {@unread} unread
          </span>
        </div>

        <h1 class="mt-4 font-display text-2xl leading-tight font-extrabold">Notifications</h1>
        <p class="mt-1 text-sm text-white/80">
          Match requests, PIN updates, stage activation and ride receipts in one place.
        </p>
      </div>

      <div class="-mt-4 flex-1 rounded-t-[32px] bg-white px-5 pt-6 pb-28 lg:col-start-2 lg:row-start-1 lg:mx-auto lg:mt-0 lg:w-full lg:max-w-[860px] lg:rounded-[28px] lg:px-7 lg:pt-7 lg:shadow-lg">
        <section class="rounded-3xl bg-app-mist p-4 ring-1 ring-slate-100">
          <div class="flex items-start justify-between gap-3">
            <div>
              <h2 class="font-display text-sm font-bold text-brand-slate">Delivery preferences</h2>
              <p class="mt-0.5 text-[11px] leading-relaxed text-muted">
                In-app inbox is always on. Choose how Vroom reaches you outside the app.
              </p>
            </div>

            <.link
              navigate="/alerts"
              class="min-h-9 shrink-0 rounded-full bg-white px-3 text-[10px] font-bold text-brand-slate ring-1 ring-slate-200"
            >
              Route alerts
            </.link>
          </div>

          <div class="mt-3 grid grid-cols-2 gap-2">
            <button
              type="button"
              id="pref-push"
              phx-click="toggle_preference"
              phx-value-key="push"
              aria-pressed={to_string(@preferences["push"])}
              class={[
                "flex min-h-11 items-center justify-between rounded-2xl px-3 text-left text-xs font-semibold ring-1 transition",
                if(@preferences["push"],
                  do: "bg-white text-brand-slate ring-brand-cyan/30",
                  else: "bg-white/60 text-muted ring-slate-200"
                )
              ]}
            >
              <span class="flex items-center gap-2">
                <.icon name="hero-device-phone-mobile" class="size-4 text-brand-cyan-deep" /> Push
              </span>
              <span class={[
                "size-2.5 rounded-full",
                if(@preferences["push"], do: "bg-emerald-500", else: "bg-slate-300")
              ]} />
            </button>

            <button
              type="button"
              id="pref-sms"
              phx-click="toggle_preference"
              phx-value-key="sms"
              aria-pressed={to_string(@preferences["sms"])}
              class={[
                "flex min-h-11 items-center justify-between rounded-2xl px-3 text-left text-xs font-semibold ring-1 transition",
                if(@preferences["sms"],
                  do: "bg-white text-brand-slate ring-brand-cyan/30",
                  else: "bg-white/60 text-muted ring-slate-200"
                )
              ]}
            >
              <span class="flex items-center gap-2">
                <.icon name="hero-chat-bubble-left-right" class="size-4 text-brand-cyan-deep" /> SMS
              </span>
              <span class={[
                "size-2.5 rounded-full",
                if(@preferences["sms"], do: "bg-emerald-500", else: "bg-slate-300")
              ]} />
            </button>

            <button
              type="button"
              id="pref-route-alerts"
              phx-click="toggle_preference"
              phx-value-key="route_alerts"
              aria-pressed={to_string(@preferences["route_alerts"])}
              class={[
                "col-span-2 flex min-h-11 items-center justify-between rounded-2xl px-3 text-left text-xs font-semibold ring-1 transition",
                if(@preferences["route_alerts"],
                  do: "bg-white text-brand-slate ring-brand-cyan/30",
                  else: "bg-white/60 text-muted ring-slate-200"
                )
              ]}
            >
              <span class="flex items-center gap-2">
                <.icon name="hero-map" class="size-4 text-brand-cyan-deep" />
                Stage-opened alerts for my routes
              </span>
              <span class={[
                "size-2.5 rounded-full",
                if(@preferences["route_alerts"], do: "bg-emerald-500", else: "bg-slate-300")
              ]} />
            </button>
          </div>
        </section>

        <div class="mt-5 flex items-center justify-between gap-3">
          <h2 class="font-display text-base font-bold text-brand-slate">Your inbox</h2>

          <button
            :if={@unread > 0}
            type="button"
            phx-click="mark_all_read"
            class="min-h-9 rounded-full bg-app-mist px-3 text-[11px] font-semibold text-brand-slate ring-1 ring-slate-200"
          >
            Mark all read
          </button>
        </div>

        <div
          :if={@notifications == []}
          class="mt-3 rounded-3xl bg-app-mist p-6 text-center ring-1 ring-slate-100"
        >
          <span class="mx-auto grid size-12 place-items-center rounded-2xl bg-white text-brand-cyan-deep">
            <.icon name="hero-bell" class="size-6" />
          </span>
          <p class="mt-3 font-display text-sm font-bold text-brand-slate">No notifications yet</p>
          <p class="mt-1 text-xs text-muted">
            New match requests and ride updates will appear here.
          </p>
        </div>

        <div class="mt-3 space-y-2">
          <article
            :for={notification <- @notifications}
            id={"notification-#{notification.id}"}
            class={[
              "rounded-2xl p-4 ring-1 transition",
              if(is_nil(notification.read_at),
                do: "bg-brand-cyan-soft/50 ring-brand-cyan/25",
                else: "bg-app-mist ring-slate-100"
              )
            ]}
          >
            <div class="flex items-start justify-between gap-3">
              <div class="min-w-0">
                <p class="font-display text-sm font-bold text-brand-slate">{notification.title}</p>
                <p :if={notification.body} class="mt-1 text-xs leading-relaxed text-slate-600">
                  {notification.body}
                </p>
              </div>

              <span
                :if={is_nil(notification.read_at)}
                class="mt-1 size-2 shrink-0 rounded-full bg-brand-cyan"
                aria-label="Unread"
              />
            </div>

            <div class="mt-3 flex items-center justify-between gap-2">
              <span class="text-[10px] text-muted">
                {Calendar.strftime(notification.inserted_at, "%d %b %H:%M")}
              </span>

              <div class="flex items-center gap-2">
                <button
                  :if={is_nil(notification.read_at)}
                  type="button"
                  phx-click="mark_read"
                  phx-value-id={notification.id}
                  class="min-h-8 rounded-full bg-white px-3 text-[10px] font-semibold text-brand-slate ring-1 ring-slate-200"
                >
                  Mark read
                </button>

                <a
                  :if={notification.url}
                  href={notification.url}
                  class="min-h-8 rounded-full bg-brand-slate px-3 py-1.5 text-[10px] font-bold text-white"
                >
                  Open
                </a>
              </div>
            </div>
          </article>
        </div>

        <PC.bottom_nav active={:notifications} role={to_string(@user.role)} />
      </div>
    </div>
    """
  end
end
