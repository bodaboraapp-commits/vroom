defmodule VirtualStageWeb.AdminLive.Settings do
  @moduledoc "Admin platform settings: AI feature switch, access and environment pointers."

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Billing, Cms, Insights}
  alias VirtualStageWeb.AdminComponents

  def mount(_params, _session, socket) do
    settings = Billing.get_settings()

    {:ok,
     socket
     |> assign(:page_title, "Setting")
     |> assign(:settings, settings)
     |> assign(:brand, Cms.brand())
     |> assign(:form, to_form(Billing.change_settings(settings), as: :settings))
     |> assign(:analytics, Insights.platform_analytics())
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
         |> put_flash(:info, "Platform settings updated.")}

      {:error, changeset} ->
        {:noreply, assign(socket, :form, to_form(changeset, as: :settings))}
    end
  end

  defp normalize(params) do
    params
    |> Map.put("ai_features_enabled", params["ai_features_enabled"] == "true")
    |> Map.put("launch_offer_active", params["launch_offer_active"] == "true")
  end

  def render(assigns) do
    ~H"""
    <AdminComponents.shell
      flash={@flash}
      active={:settings}
      kicker="Admin ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â· Setting"
      title="Setting"
      subtitle="Platform-wide switches, access and the operator environment."
    >
      <:aside>
        <div class="grid grid-cols-3 gap-2">
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Admins</p>

            <p class="font-display text-lg font-bold tabular-nums">{@analytics.users.admins}</p>
          </div>

          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Users</p>

            <p class="font-display text-lg font-bold tabular-nums">{@analytics.users.total}</p>
          </div>

          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Fees</p>

            <p class="font-display text-sm font-bold tabular-nums">
              {AdminComponents.money(@analytics.money.total_fees)}
            </p>
          </div>
        </div>
      </:aside>

      <section>
        <div class="flex flex-wrap items-center justify-between gap-2">
          <h2 class="font-display text-base font-bold text-brand-slate">Website &amp; branding</h2>

          <span class="rounded-full bg-app-mist px-2.5 py-1 text-[10px] font-semibold text-muted ring-1 ring-slate-200">
            {@brand.colour_scheme_label}
          </span>
        </div>

        <a
          id="website-settings-link"
          href="/admin/settings/website"
          class="mt-3 flex min-h-12 items-center justify-between rounded-2xl bg-app-mist px-4 text-sm font-semibold text-brand-slate ring-1 ring-slate-100"
        >
          <span class="flex min-w-0 items-center gap-2">
            <.icon name="hero-globe-alt" class="size-4 shrink-0 text-brand-cyan-deep" />
            <span class="min-w-0">
              <span class="block">{@brand.app_name}</span>
              <span class="block truncate text-[11px] font-normal text-muted">{@brand.tagline}</span>
            </span>
          </span>

          <span class="flex items-center gap-1 text-[11px] text-muted">
            App name ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â· tagline ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â· colour
            <.icon name="hero-chevron-right" class="size-4" />
          </span>
        </a>
      </section>

      <section>
        <h2 class="font-display text-base font-bold text-brand-slate">AI features</h2>

        <.form
          for={@form}
          id="platform-settings-form"
          phx-change="validate"
          phx-submit="save"
          class="mt-3 space-y-4"
        >
          <div class="flex items-center justify-between rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100">
            <div>
              <p class="text-sm font-semibold text-brand-slate">AI features enabled</p>

              <p class="text-xs text-muted">
                Fuel advisor, NL search, chat guard, digests and dispute dossiers.
                Local heuristics stay available if a provider is down.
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

          <div class="rounded-2xl bg-brand-cyan-soft/60 p-4 ring-1 ring-brand-cyan/25">
            <p class="text-sm font-semibold text-brand-slate">Carbon baseline</p>

            <p class="mb-3 text-xs text-muted">
              Used for every Green Receipt and platform climate counter. Default
              is <span class="font-semibold text-brand-slate">0.1800 kg CO\u2082/km</span>.
            </p>

            <.input
              field={@form[:co2_factor_kg_per_km]}
              type="number"
              step="0.0001"
              min="0.0001"
              max="1"
              label={"CO" <> <<0xE2, 0x82, 0x82>> <> " factor (kg per km)"}
            />
          </div>

          <div class="rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100">
            <p class="text-sm font-semibold text-brand-slate">Stage fees &amp; launch offer</p>

            <p class="mb-3 text-xs text-muted">
              Rider matchmaking fee and driver virtual-stage fee. Accepting a match is free; fuel share goes directly to the driver.
            </p>

            <div class="grid gap-3 sm:grid-cols-2">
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
                label="Virtual-stage fee (KES)"
              />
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

            <label class="mt-3 flex items-center justify-between gap-3">
              <span class="text-sm text-brand-slate">Launch offer active</span>
              <input
                type="checkbox"
                name="settings[launch_offer_active]"
                value="true"
                checked={@form[:launch_offer_active].value == true}
                class="size-5 rounded border-slate-300 text-brand-cyan focus:ring-brand-cyan"
              />
            </label>
          </div>

          <button
            type="submit"
            phx-disable-with="SavingÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¦"
            class="min-h-14 w-full rounded-full bg-brand-slate py-4 font-semibold text-white shadow-md"
          >
            Save settings
          </button>
        </.form>

        <p :if={@saved} class="mt-2 text-center text-xs font-semibold text-emerald-600">
          Saved.
        </p>
      </section>

      <section>
        <h2 class="font-display text-base font-bold text-brand-slate">Access &amp; environment</h2>

        <div class="mt-3 space-y-2">
          <a
            href="/admin/integrations"
            class="flex min-h-12 items-center justify-between rounded-2xl bg-app-mist px-4 text-sm font-semibold text-brand-slate ring-1 ring-slate-100"
          >
            <span class="flex items-center gap-2">
              <.icon name="hero-link" class="size-4 text-brand-cyan-deep" /> Integration status
            </span>

            <span class="flex items-center gap-1 text-[11px] text-muted">
              SMS ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â· M-Pesa ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â· KYC ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â· Push ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â· AI
              <.icon name="hero-chevron-right" class="size-4" />
            </span>
          </a>

          <a
            href="/admin/payments"
            class="flex min-h-12 items-center justify-between rounded-2xl bg-app-mist px-4 text-sm font-semibold text-brand-slate ring-1 ring-slate-100"
          >
            <span class="flex items-center gap-2">
              <.icon name="hero-banknotes" class="size-4 text-brand-cyan-deep" /> Payment ledger
            </span>

            <span class="flex items-center gap-1 text-[11px] text-muted">
              KES {@settings.traveler_stage_fee_kes} rider / {@settings.driver_stage_fee_kes} stage
              <.icon name="hero-chevron-right" class="size-4" />
            </span>
          </a>

          <div class="rounded-2xl bg-app-mist px-4 py-3 text-sm ring-1 ring-slate-100">
            <p class="flex items-center gap-2 font-semibold text-brand-slate">
              <.icon name="hero-shield-check" class="size-4 text-brand-cyan-deep" /> Admin access
            </p>

            <p class="mt-1 text-[11px] leading-relaxed text-muted">
              Admins sign in through <span class="font-semibold text-brand-slate">/admin/login</span>.
              Roles are checked server-side on every admin route; non-admins are
              bounced back to their rider or driver view.
            </p>
          </div>
        </div>
      </section>
    </AdminComponents.shell>
    """
  end
end
