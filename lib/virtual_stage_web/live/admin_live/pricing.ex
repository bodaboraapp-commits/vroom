defmodule VirtualStageWeb.AdminLive.Pricing do
  @moduledoc "Admin pricing: stage fees and launch-offer credits."

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Billing, Insights}
  alias VirtualStageWeb.AdminComponents

  def mount(_params, _session, socket) do
    settings = Billing.get_settings()

    {:ok,
     socket
     |> assign(:page_title, "Pricing")
     |> assign(:settings, settings)
     |> assign(:form, to_form(Billing.change_settings(settings), as: :settings))
     |> assign(:stats, Insights.platform_stats())
     |> assign(:saved, false)}
  end

  def handle_event("validate", %{"settings" => params}, socket) do
    {:noreply,
     assign(socket,
       form:
         to_form(Billing.change_settings(socket.assigns.settings, normalize(params)),
           as: :settings
         ),
       saved: false
     )}
  end

  def handle_event("save", %{"settings" => params}, socket) do
    case Billing.update_settings(socket.assigns.settings, normalize(params)) do
      {:ok, settings} ->
        {:noreply,
         socket
         |> assign(:settings, settings)
         |> assign(:form, to_form(Billing.change_settings(settings), as: :settings))
         |> assign(:saved, true)
         |> put_flash(:info, "Pricing updated. New bookings use the new fees.")}

      {:error, changeset} ->
        {:noreply, assign(socket, :form, to_form(changeset, as: :settings))}
    end
  end

  defp normalize(params) do
    Map.put(params, "launch_offer_active", params["launch_offer_active"] == "true")
  end

  def render(assigns) do
    ~H"""
    <AdminComponents.shell
      flash={@flash}
      active={:pricing}
      kicker="Admin · Pricing"
      title="Pricing"
      subtitle="Flat stage fees and launch credits. The platform never takes a cut of the fuel share."
    >
      <:aside>
        <div class="grid grid-cols-3 gap-2">
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Traveler</p>
            <p class="font-display text-lg font-bold tabular-nums">
              KES {@settings.traveler_stage_fee_kes}
            </p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Driver</p>
            <p class="font-display text-lg font-bold tabular-nums">
              KES {@settings.driver_stage_fee_kes}
            </p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Earned</p>
            <p class="font-display text-sm font-bold tabular-nums">
              {AdminComponents.money(@stats.revenue_kes)}
            </p>
          </div>
        </div>
      </:aside>

      <section>
        <div class="flex items-center justify-between">
          <h2 class="font-display text-base font-bold text-brand-slate">Stage fees</h2>
          <span class="rounded-full bg-brand-cyan-soft px-2.5 py-1 text-[11px] font-semibold text-brand-cyan-deep">
            Zero escrow
          </span>
        </div>

        <.form
          for={@form}
          id="pricing-form"
          phx-change="validate"
          phx-submit="save"
          class="mt-3 space-y-4"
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

          <div class="rounded-2xl bg-brand-cyan-soft/60 p-4 ring-1 ring-brand-cyan/25">
            <p class="text-sm font-semibold text-brand-slate">Carbon baseline</p>
            <p class="mb-3 text-xs text-muted">
              Used for every Green Receipt and platform climate counter. Default
              is <span class="font-semibold text-brand-slate">0.1800 kg CO₂/km</span>.
            </p>
            <.input
              field={@form[:co2_factor_kg_per_km]}
              type="number"
              step="0.0001"
              min="0.0001"
              max="1"
              label="CO₂ factor (kg per km)"
            />
          </div>

          <p class="rounded-2xl bg-app-mist px-3.5 py-2.5 text-[11px] leading-relaxed text-muted ring-1 ring-slate-100">
            These are the only amounts Virtual Stage charges. Fuel share is paid
            directly to the driver's Lipa na Pochi at the stage.
          </p>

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

          <button
            type="submit"
            phx-disable-with="Saving…"
            class="min-h-14 w-full rounded-full bg-brand-slate py-4 font-semibold text-white shadow-md"
          >
            Save pricing
          </button>
        </.form>

        <p :if={@saved} class="mt-2 text-center text-xs font-semibold text-emerald-600">
          Saved. New charges use these values.
        </p>

        <a
          href="/admin/settings"
          class="mt-4 flex min-h-12 items-center justify-between rounded-2xl bg-brand-cyan-soft px-4 text-sm font-semibold text-brand-cyan-deep ring-1 ring-brand-cyan/25"
        >
          <span class="flex items-center gap-2">
            <.icon name="hero-cog-6-tooth" class="size-4" /> Platform settings &amp; AI toggle
          </span>
          <.icon name="hero-chevron-right" class="size-4" />
        </a>
      </section>
    </AdminComponents.shell>
    """
  end
end
