defmodule VirtualStageWeb.AdminLive.Settings do
  @moduledoc """
  Admin pricing & launch-offer center (`/admin`). Singleton platform settings:
  traveler/driver stage fees, launch promo credits and the AI feature switch.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Billing, Insights}
  alias VirtualStageWeb.AdminComponents
  alias VirtualStageWeb.PreviewComponents, as: PC

  def mount(_params, _session, socket) do
    settings = Billing.get_settings()

    {:ok,
     socket
     |> assign(:page_title, "Admin settings")
     |> assign(:settings, settings)
     |> assign(:form, to_form(Billing.change_settings(settings), as: :settings))
     |> assign(:stats, Insights.platform_stats())
     |> assign(:saved, false)}
  end

  def handle_event("validate", %{"settings" => params}, socket) do
    {:noreply,
     assign(socket,
       form: to_form(Billing.change_settings(socket.assigns.settings, params), as: :settings),
       saved: false
     )}
  end

  def handle_event("save", %{"settings" => params}, socket) do
    case Billing.update_settings(socket.assigns.settings, params) do
      {:ok, settings} ->
        {:noreply,
         socket
         |> assign(:settings, settings)
         |> assign(:form, to_form(Billing.change_settings(settings), as: :settings))
         |> assign(:saved, true)
         |> put_flash(:info, "Platform settings updated.")}

      {:error, changeset} ->
        {:noreply, assign(socket, :form, to_form(changeset, as: :settings))}
    end
  end

  def handle_event("logout", _params, socket) do
    {:noreply, redirect(socket, to: "/logout")}
  end

  def render(assigns) do
    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:grid lg:min-h-[calc(100dvh-4rem)] lg:max-w-[1440px] lg:grid-cols-[380px_minmax(0,1fr)] lg:items-start lg:gap-6 lg:bg-transparent lg:p-6">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />
      <div class="rounded-b-[32px] bg-brand-slate px-6 pt-6 pb-8 text-white shadow-sm lg:sticky lg:top-20 lg:col-start-1 lg:row-span-2 lg:max-h-[calc(100dvh-6rem)] lg:overflow-y-auto lg:rounded-[28px] lg:shadow-lg">
        <PC.status_bar />
        <div class="mt-4 flex items-start justify-between">
          <div>
            <p class="text-xs font-semibold tracking-[0.16em] text-brand-cyan uppercase">
              Admin · Platform
            </p>
            <h1 class="mt-1 font-display text-2xl font-extrabold">Platform settings</h1>
          </div>
          <span class="rounded-full bg-brand-cyan/15 px-3 py-2 text-[11px] font-semibold text-brand-cyan ring-1 ring-brand-cyan/25">
            Admin
          </span>
        </div>

        <AdminComponents.admin_links active={:settings} />
        <AdminComponents.switch_view />

        <div class="mt-4 grid grid-cols-3 gap-2">
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Users</p>
            <p class="font-display text-lg font-bold tabular-nums">{@stats.users}</p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Open stages</p>
            <p class="font-display text-lg font-bold tabular-nums">{@stats.open_trips}</p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Fees earned</p>
            <p class="font-display text-lg font-bold tabular-nums">{@stats.revenue_kes}</p>
          </div>
        </div>
      </div>

      <div class="-mt-4 flex flex-1 flex-col rounded-t-[32px] bg-white px-5 pt-6 pb-8 lg:col-start-2 lg:row-start-1 lg:mx-auto lg:mt-0 lg:w-full lg:max-w-[860px] lg:rounded-[28px] lg:px-7 lg:pt-7 lg:shadow-lg">
        <.form
          for={@form}
          id="platform-settings-form"
          phx-change="validate"
          phx-submit="save"
          class="space-y-4"
        >
          <div class="grid grid-cols-2 gap-3">
            <.input
              field={@form[:traveler_stage_fee_kes]}
              type="number"
              step="1"
              min="0"
              label="Traveler fee (KES)"
            />
            <.input
              field={@form[:driver_stage_fee_kes]}
              type="number"
              step="1"
              min="0"
              label="Driver fee (KES)"
            />
          </div>

          <div class="rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100">
            <p class="text-sm font-semibold text-brand-slate">Launch offer</p>
            <p class="mb-3 text-xs text-muted">
              New accounts automatically receive the promo credits below.
            </p>
            <label class="mb-3 flex items-center justify-between gap-3">
              <span class="text-sm text-brand-slate">Offer active</span>
              <input
                type="checkbox"
                name="settings[launch_offer_active]"
                value="true"
                checked={@form[:launch_offer_active].value == true}
                class="size-5 rounded border-slate-300 text-brand-cyan focus:ring-brand-cyan"
              />
            </label>
            <div class="grid grid-cols-2 gap-3">
              <.input
                field={@form[:launch_free_traveler_swipes]}
                type="number"
                min="0"
                label="Free traveler swipes"
              />
              <.input
                field={@form[:launch_free_driver_matches]}
                type="number"
                min="0"
                label="Free driver matches"
              />
            </div>
          </div>

          <div class="flex items-center justify-between rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100">
            <div>
              <p class="text-sm font-semibold text-brand-slate">AI features</p>
              <p class="text-xs text-muted">
                Fuel advisor, NL search, chat guard, digests and dossiers.
              </p>
            </div>
            <label class="relative inline-flex cursor-pointer items-center">
              <input
                type="checkbox"
                name="settings[ai_features_enabled]"
                value="true"
                checked={@form[:ai_features_enabled].value == true}
                class="peer sr-only"
              />
              <span class="h-7 w-12 rounded-full bg-slate-200 transition peer-checked:bg-brand-cyan"></span>
              <span class="absolute left-0.5 size-6 rounded-full bg-white shadow transition peer-checked:translate-x-5"></span>
            </label>
          </div>

          <button
            type="submit"
            phx-disable-with="Saving…"
            class="min-h-14 w-full rounded-full bg-brand-slate py-4 font-semibold text-white shadow-md"
          >
            Save platform settings
          </button>
        </.form>

        <a
          href="/admin/insights"
          class="mt-4 flex min-h-12 items-center justify-between rounded-2xl bg-brand-cyan-soft px-4 text-sm font-semibold text-brand-cyan-deep ring-1 ring-brand-cyan/25"
        >
          <span class="flex items-center gap-2">
            <.icon name="hero-sparkles" class="size-4" /> Open AI operations center
          </span>
          <.icon name="hero-chevron-right" class="size-4" />
        </a>

        <a href="/logout" class="mt-6 block text-center text-sm font-semibold text-rose-600">
          Sign out
        </a>
      </div>
    </div>
    """
  end
end
