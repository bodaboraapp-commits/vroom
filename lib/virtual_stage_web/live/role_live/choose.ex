defmodule VirtualStageWeb.RoleLive.Choose do
  @moduledoc """
  Post-OTP role chooser: the commuter picks a travel view (rider or driver) and
  the app splits into the matching experience.

  No role is persisted — the choice is a navigation decision. The bottom menus,
  settings and the landing page let a commuter switch view at any time.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Accounts, Billing, Transit}
  alias VirtualStageWeb.PreviewComponents, as: PC
  alias VirtualStageWeb.RoleRouting

  def mount(_params, _session, socket) do
    user = socket.assigns.current_user
    vehicle = Transit.get_vehicle_for(user)

    {:ok,
     socket
     |> assign(:page_title, "Choose your view")
     |> assign(:user, user)
     |> assign(:vehicle, vehicle)
     |> assign(:wallet, Billing.wallet_summary(user))
     |> assign(:active_ride, Transit.active_ride_for(user))
     |> assign(
       :driver_ready?,
       Accounts.driver_ready?(user) and not RoleRouting.incomplete_profile?(user)
     )
     |> assign(:admin?, user.role == :admin)
     |> assign(:driver_steps, driver_steps(user, vehicle))
     |> assign(
       :driver_first?,
       Accounts.driver_ready?(user) or user.kyc_status == :verified
     )
     |> assign(
       :both_roles?,
       Accounts.driver_ready?(user) and not RoleRouting.incomplete_profile?(user)
     )
     |> assign(:profile_complete?, not RoleRouting.incomplete_profile?(user))}
  end

  def handle_event("choose_traveler", _params, socket) do
    {:noreply, redirect(socket, to: "/auth/role?role=traveler")}
  end

  def handle_event("choose_driver", _params, socket) do
    {:noreply, redirect(socket, to: "/auth/role?role=driver")}
  end

  defp driver_steps(user, vehicle) do
    [
      %{label: "Profile details", ok: not RoleRouting.incomplete_profile?(user)},
      %{label: "Selfie verification", ok: user.kyc_status == :verified},
      %{label: "Vehicle details", ok: not is_nil(vehicle)},
      %{label: "Lipa na Pochi number", ok: not is_nil(user.pochi_phone_number)}
    ]
  end

  defp first_name(nil), do: "commuter"
  defp first_name(name), do: name |> String.split() |> List.first()

  def render(assigns) do
    assigns = assign(assigns, :driver_label, driver_label(assigns))

    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:my-6 lg:min-h-[calc(100dvh-4rem)] lg:max-w-[820px] lg:overflow-hidden lg:rounded-[28px] lg:shadow-lg">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />
      <div class="rounded-b-[32px] bg-brand-cyan px-6 pt-7 pb-9 text-brand-slate shadow-sm">
        <div class="mt-3 flex items-start justify-between gap-3">
          <div>
            <p class="text-xs font-semibold tracking-[0.16em] text-brand-slate/60 uppercase">
              Karibu, {first_name(@user.full_name)}
            </p>

            <h1 class="mt-1 font-display text-2xl leading-tight font-extrabold">
              How are you travelling today?
            </h1>

            <p class="mt-1.5 max-w-[280px] text-sm leading-snug text-brand-slate/75">
              {if @both_roles?,
                do: "Pick a view. You can switch between riding and driving any time.",
                else:
                  "Start with rider view. Driver mode unlocks after verification, vehicle and Pochi."}
            </p>
          </div>

          <PC.avatar
            initials={VirtualStageWeb.ViewModels.initials(@user.full_name)}
            tone={VirtualStageWeb.ViewModels.tone_for(@user.id)}
            size="md"
            ring
          />
        </div>
      </div>

      <div class="-mt-4 flex flex-1 flex-col rounded-t-[32px] bg-white px-5 pt-5 pb-8">
        <div
          :if={@admin?}
          class="mb-4 flex items-center justify-between gap-2 rounded-2xl bg-callout-navy px-4 py-3 text-white"
        >
          <div>
            <p class="text-[10px] font-bold tracking-[0.14em] text-brand-cyan uppercase">
              Admin mode
            </p>

            <p class="text-xs text-white/60">Pick a view to open the commuter app.</p>
          </div>

          <a
            href="/auth/role?role=admin"
            class="rounded-full bg-white/10 px-3 py-1.5 text-[11px] font-semibold text-white ring-1 ring-white/15"
          >
            Admin center
          </a>
        </div>
        <div class="mt-5 grid grid-cols-1 gap-4 sm:grid-cols-2">
          <%= if @driver_first? do %>
            <.driver_card
              ready?={@driver_ready?}
              profile_complete?={@profile_complete?}
              steps={@driver_steps}
              label={@driver_label}
            />
            <.rider_card wallet={@wallet} active_ride={@active_ride} />
          <% else %>
            <.rider_card wallet={@wallet} active_ride={@active_ride} />
            <.driver_card
              ready?={@driver_ready?}
              profile_complete?={@profile_complete?}
              steps={@driver_steps}
              label={@driver_label}
            />
          <% end %>
        </div>

        <div class="mt-5 flex items-center justify-between rounded-2xl bg-app-mist px-4 py-3 text-xs">
          <span class="flex items-center gap-1.5 text-muted">
            <.icon name="hero-shield-check" class="size-4 text-brand-cyan-deep" />
            {if @both_roles?,
              do: "Switch any time from the menu",
              else: "Driver mode unlocks after setup"}
          </span>

          <span class="flex items-center gap-3 font-semibold">
            <a
              href={~p"/settings"}
              class="text-brand-slate underline decoration-slate-300 underline-offset-2"
            >
              Settings
            </a>
            <a href={~p"/logout"} class="text-rose-600">Sign out</a>
          </span>
        </div>

        <div :if={@user.role == :admin} class="mt-3">
          <a
            href={~p"/admin"}
            class="flex min-h-11 items-center justify-between rounded-2xl bg-callout-navy px-4 text-sm font-semibold text-white"
          >
            <span class="flex items-center gap-2">
              <.icon name="hero-cog-6-tooth" class="size-4 text-brand-cyan" /> Admin center
            </span>
            <.icon name="hero-chevron-right" class="size-4 text-white/60" />
          </a>
        </div>

        <p class="mt-auto pt-6 text-center text-[11px] leading-relaxed text-muted">
          Verified drivers only · 4-digit meetup PIN · Vroom never holds
          your fuel money.
        </p>
      </div>
    </div>
    """
  end

  attr :wallet, :map, required: true
  attr :active_ride, :any, default: nil

  defp rider_card(assigns) do
    ~H"""
    <button
      type="button"
      id="choose-traveler"
      phx-click="choose_traveler"
      class="group flex h-full w-full flex-col rounded-3xl border-2 border-brand-cyan bg-white p-5 text-left shadow-sm transition hover:bg-brand-cyan-soft/60 active:scale-[0.99]"
    >
      <div class="flex items-start justify-between gap-3">
        <span class="grid size-12 shrink-0 place-items-center rounded-2xl bg-brand-cyan-soft text-brand-cyan-deep ring-1 ring-brand-cyan/20">
          <.icon name="hero-briefcase" class="size-6" />
        </span>

        <span class="inline-flex items-center gap-1 rounded-full bg-brand-cyan-soft px-2.5 py-1 text-[11px] font-semibold text-brand-cyan-deep">
          Rider view
        </span>
      </div>

      <h2 class="mt-3 font-display text-lg font-bold text-brand-slate">I'm riding</h2>

      <p class="mt-1 text-sm leading-relaxed text-slate-600">
        Search your route, swipe through verified drivers, pick your exact seat
        and pay the rider booking fee before the meetup PIN.
      </p>

      <div class="mt-3 flex flex-wrap gap-1.5">
        <span class="rounded-full bg-app-mist px-2.5 py-1 text-[11px] font-semibold text-brand-slate ring-1 ring-slate-200">
          Wallet KES {@wallet.balance}
        </span>

        <span class="rounded-full bg-app-mist px-2.5 py-1 text-[11px] font-semibold text-brand-slate ring-1 ring-slate-200">
          {@wallet.free_traveler_credits} free swipes
        </span>

        <span
          :if={@active_ride}
          class="rounded-full bg-brand-cyan-soft px-2.5 py-1 text-[11px] font-semibold text-brand-cyan-deep ring-1 ring-brand-cyan/25"
        >
          Ride in progress
        </span>
      </div>

      <div class="mt-auto pt-5">
        <span class="flex min-h-12 w-full items-center justify-center gap-2 rounded-full bg-brand-cyan font-display text-sm font-bold text-white">
          {if @active_ride, do: "Resume my ride", else: "Continue as rider"}
          <.icon name="hero-arrow-right" class="size-4" />
        </span>
      </div>
    </button>
    """
  end

  attr :ready?, :boolean, required: true
  attr :profile_complete?, :boolean, required: true
  attr :steps, :list, required: true
  attr :label, :string, required: true

  defp driver_card(assigns) do
    ~H"""
    <button
      type="button"
      id="choose-driver"
      phx-click="choose_driver"
      class="group flex h-full w-full flex-col rounded-3xl border border-slate-200 bg-app-mist p-5 text-left shadow-sm transition hover:border-brand-cyan hover:bg-white active:scale-[0.99]"
    >
      <div class="flex items-start justify-between gap-3">
        <span class="grid size-12 shrink-0 place-items-center rounded-2xl bg-callout-navy text-brand-cyan">
          <.icon name="hero-steering-wheel" class="size-6" />
        </span>

        <span class={[
          "inline-flex items-center gap-1 rounded-full px-2.5 py-1 text-[11px] font-semibold ring-1",
          (@ready? && "bg-emerald-50 text-emerald-700 ring-emerald-200") ||
            "bg-white text-amber-700 ring-amber-200"
        ]}>
          {if @ready?, do: "Ready to drive", else: "Setup needed"}
        </span>
      </div>

      <h2 class="mt-3 font-display text-lg font-bold text-brand-slate">
        {cond do
          @ready? -> "I'm driving"
          @profile_complete? -> "Finish driver setup"
          true -> "Register as a driver"
        end}
      </h2>

      <p class="mt-1 text-sm leading-relaxed text-slate-600">
        Publish virtual stages on your route, open the seats you want to fill
        and accept matches. Each published stage carries a one-off,
        non-refundable virtual-stage fee — accepting matches is free.
      </p>

      <ul class="mt-3 space-y-1.5">
        <li :for={step <- @steps} class="flex items-center gap-2 text-xs">
          <span class={[
            "grid size-4 place-items-center rounded-full",
            (step.ok && "bg-emerald-100 text-emerald-700") ||
              "bg-white text-slate-400 ring-1 ring-slate-200"
          ]}>
            <.icon name={if(step.ok, do: "hero-check", else: "hero-minus")} class="size-2.5" />
          </span>
          <span class={(step.ok && "text-brand-slate") || "text-muted"}>{step.label}</span>
          <span class="ml-auto text-[11px] font-semibold text-muted">
            {if step.ok, do: "Done", else: "Needed"}
          </span>
        </li>
      </ul>

      <div class="mt-auto pt-5">
        <span class="flex min-h-12 w-full items-center justify-center gap-2 rounded-full bg-brand-slate font-display text-sm font-bold text-white">
          {@label} <.icon name="hero-arrow-right" class="size-4" />
        </span>
      </div>
    </button>
    """
  end

  defp driver_label(assigns) do
    cond do
      assigns.driver_ready? -> "Open driver console"
      not assigns.profile_complete? -> "Set up driver profile"
      assigns.user.kyc_status != :verified -> "Verify my identity"
      true -> "Finish driver setup"
    end
  end
end
