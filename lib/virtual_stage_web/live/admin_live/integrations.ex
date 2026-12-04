defmodule VirtualStageWeb.AdminLive.Integrations do
  @moduledoc "Admin integrations: provider connection status and required secrets."

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Admin, Firebase, Integrations}
  alias VirtualStageWeb.AdminComponents

  def mount(_params, _session, socket) do
    integrations = Admin.integration_status()

    {:ok,
     socket
     |> assign(:page_title, "Integration")
     |> assign(:integrations, integrations)
     |> assign(:live_count, Enum.count(integrations, &(&1.mode == :live)))
     |> assign(:simulated_count, Enum.count(integrations, &(&1.mode == :simulated)))
     |> assign_firebase()}
  end

  def handle_event("save_firebase", %{"firebase" => params}, socket) do
    case Integrations.update_firebase_setting(params) do
      {:ok, _setting} ->
        {:noreply,
         socket
         |> assign_firebase()
         |> put_flash(:info, "Firebase login settings saved.")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply,
         socket
         |> assign(:firebase_form, to_form(changeset, as: :firebase))
         |> put_flash(:error, "Check the Firebase fields and try again.")}

      {:error, _reason} ->
        {:noreply,
         put_flash(
           socket,
           :error,
           "Could not save Firebase settings. The service-account JSON must be a valid Firebase service account."
         )}
    end
  end

  defp assign_firebase(socket) do
    setting = Integrations.firebase_setting()

    socket
    |> assign(:firebase_setting, setting)
    |> assign(
      :firebase_form,
      to_form(Integrations.FirebaseSetting.changeset(setting, %{}), as: :firebase)
    )
    |> assign(:firebase_ready?, Firebase.login_enabled?())
    |> assign(:firebase_service_account?, Integrations.service_account_configured?())
  end

  def render(assigns) do
    ~H"""
    <AdminComponents.shell
      flash={@flash}
      active={:integrations}
      kicker="Admin · Integration"
      title="Integration"
      subtitle="Who the platform talks to: SMS, payments, KYC, Web Push, Maps and AI. Secrets stay in the environment."
    >
      <:aside>
        <div class="grid grid-cols-3 gap-2">
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Providers</p>
            <p class="font-display text-lg font-bold tabular-nums">{length(@integrations)}</p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Live</p>
            <p class="font-display text-lg font-bold tabular-nums text-brand-cyan">{@live_count}</p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Simulated</p>
            <p class="font-display text-lg font-bold tabular-nums">{@simulated_count}</p>
          </div>
        </div>
      </:aside>

      <section>
        <div class="flex flex-wrap items-center justify-between gap-2">
          <h2 class="font-display text-base font-bold text-brand-slate">Provider connections</h2>
          <span class="rounded-full bg-app-mist px-2.5 py-1 text-[11px] font-semibold text-muted ring-1 ring-slate-200">
            Secrets are read from environment variables
          </span>
        </div>

        <div class="mt-3 space-y-2.5">
          <details
            :for={integration <- @integrations}
            class="group rounded-2xl bg-app-mist ring-1 ring-slate-100 transition open:bg-white open:ring-slate-200"
          >
            <summary class="flex cursor-pointer list-none items-start justify-between gap-3 p-3.5 [&::-webkit-details-marker]:hidden">
              <div class="min-w-0">
                <p class="flex items-center gap-1.5 text-sm font-bold text-brand-slate">
                  {integration.name}
                  <span class={[
                    "rounded-full px-2 py-0.5 text-[10px] font-bold",
                    (integration.mode == :live && "bg-emerald-50 text-emerald-700") ||
                      (integration.mode == :simulated && "bg-amber-50 text-amber-700") ||
                      "bg-rose-50 text-rose-600"
                  ]}>
                    {mode_label(integration.mode)}
                  </span>
                </p>
                <p class="mt-0.5 text-[11px] text-muted">{integration.purpose}</p>
              </div>
              <.icon
                name="hero-chevron-down"
                class="mt-0.5 size-4 shrink-0 text-slate-400 transition-transform group-open:rotate-180"
              />
            </summary>

            <div class="border-t border-slate-100 px-3.5 pt-2.5 pb-3.5">
              <p class="truncate font-mono text-[10px] text-muted">{integration.module_label}</p>

              <div class="mt-2 flex flex-wrap gap-1.5">
                <span
                  :for={{env, set?} <- integration.env_status}
                  class={[
                    "inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[10px] font-semibold",
                    (set? && "bg-emerald-50 text-emerald-700") ||
                      "bg-white text-muted ring-1 ring-slate-200"
                  ]}
                >
                  <.icon name={if(set?, do: "hero-check", else: "hero-minus")} class="size-2.5" />
                  {env}
                </span>
              </div>
            </div>
          </details>
        </div>

        <p class="mt-3 rounded-2xl bg-brand-cyan-soft px-3.5 py-2.5 text-[11px] leading-relaxed text-brand-cyan-deep ring-1 ring-brand-cyan/25">
          Live providers require their keys in the deploy environment
          (`config/runtime.exs`). Missing keys keep the safe dev simulators active;
          no secret is ever shown here.
        </p>

        <section>
          <div class="flex flex-wrap items-center justify-between gap-2">
            <div>
              <h2 class="font-display text-base font-bold text-brand-slate">Firebase rider login</h2>
              <p class="mt-0.5 text-[11px] text-muted">
                Production phone authentication. Development and demo mode keep the console OTP.
              </p>
            </div>
            <span class={[
              "rounded-full px-2.5 py-1 text-[11px] font-semibold ring-1",
              @firebase_ready? && "bg-emerald-50 text-emerald-700 ring-emerald-200",
              !@firebase_ready? && "bg-amber-50 text-amber-700 ring-amber-200"
            ]}>
              {if @firebase_ready?, do: "Active", else: "Configured for production"}
            </span>
          </div>

          <.form
            for={@firebase_form}
            id="firebase-form"
            phx-submit="save_firebase"
            class="mt-3 rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100 sm:p-4"
          >
            <div class="flex items-center justify-between gap-3 rounded-xl bg-white p-3 ring-1 ring-slate-200">
              <div>
                <p class="text-sm font-semibold text-brand-slate">Enable Firebase login</p>
                <p class="mt-0.5 text-[11px] text-muted">Production only; dev and test keep OTP.</p>
              </div>
              <.input
                field={@firebase_form[:enabled]}
                type="checkbox"
                label=""
                class="size-5 rounded border-slate-300 text-brand-cyan focus:ring-0"
              />
            </div>

            <div class="mt-3 grid gap-3 sm:grid-cols-2">
              <.input
                field={@firebase_form[:project_id]}
                label="Project ID"
                placeholder="komiuta"
                class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
              />
              <.input
                field={@firebase_form[:web_api_key]}
                label="Web API key"
                placeholder="AIza..."
                class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
              />
              <.input
                field={@firebase_form[:auth_domain]}
                label="Auth domain"
                placeholder="komiuta.firebaseapp.com"
                class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
              />
              <.input
                field={@firebase_form[:app_id]}
                label="App ID"
                placeholder="1:99186909972:web:..."
                class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
              />
            </div>

            <details class="mt-3 rounded-xl bg-white p-3 ring-1 ring-slate-200">
              <summary class="cursor-pointer list-none text-xs font-semibold text-brand-slate [&::-webkit-details-marker]:hidden">
                Advanced settings <span class="font-normal text-muted">(optional)</span>
              </summary>

              <div class="mt-3 grid gap-3 sm:grid-cols-2">
                <.input
                  field={@firebase_form[:messaging_sender_id]}
                  label="Messaging sender ID"
                  placeholder="99186909972"
                  class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
                />
                <.input
                  field={@firebase_form[:storage_bucket]}
                  label="Storage bucket"
                  placeholder="komiuta.firebasestorage.app"
                  class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
                />
                <.input
                  field={@firebase_form[:measurement_id]}
                  label="Measurement ID"
                  placeholder="G-..."
                  class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
                />
                <.input
                  field={@firebase_form[:recaptcha_site_key]}
                  label="reCAPTCHA site key"
                  placeholder="6L..."
                  class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-medium text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
                />
              </div>

              <div class="mt-3">
                <.input
                  field={@firebase_form[:service_account_json]}
                  type="textarea"
                  rows="3"
                  label="Service-account JSON (encrypted at rest)"
                  placeholder="Leave blank to use FIREBASE_SERVICE_ACCOUNT_JSON from the environment."
                  class="w-full rounded-xl border border-slate-200 bg-white px-3 py-2 font-mono text-[10px] text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
                />
                <p class="mt-1 text-[11px] text-muted">
                  Service account:
                  <span class="font-semibold text-brand-slate">
                    {if @firebase_service_account?,
                      do: "configured",
                      else: "not configured"}
                  </span>
                  · never shown again after saving.
                </p>
              </div>
            </details>

            <button
              type="submit"
              phx-disable-with="Saving…"
              class="mt-4 min-h-11 w-full rounded-xl bg-brand-slate py-2.5 text-sm font-semibold text-white"
            >
              Save Firebase settings
            </button>
          </.form>

          <p class="mt-3 rounded-2xl bg-brand-cyan-soft px-3.5 py-2.5 text-[11px] leading-relaxed text-brand-cyan-deep ring-1 ring-brand-cyan/25">
            The browser receives only the public Web SDK config. Phoenix verifies Firebase ID tokens
            against Google's rotating keys before creating a session; the service-account secret is
            used only for privileged admin operations and should also be provided as
            <span class="font-mono">FIREBASE_SERVICE_ACCOUNT_JSON</span>
            in production.
          </p>
        </section>

        <a
          href="/admin/settings"
          class="mt-4 flex min-h-12 items-center justify-between rounded-2xl bg-app-mist px-4 text-sm font-semibold text-brand-slate ring-1 ring-slate-200"
        >
          <span class="flex items-center gap-2">
            <.icon name="hero-cog-6-tooth" class="size-4 text-brand-cyan-deep" /> Platform settings
          </span>
          <.icon name="hero-chevron-right" class="size-4 text-slate-400" />
        </a>
      </section>
    </AdminComponents.shell>
    """
  end

  defp mode_label(:live), do: "live"
  defp mode_label(:simulated), do: "simulated"
  defp mode_label(:missing), do: "missing"
  defp mode_label(_), do: "unknown"
end
