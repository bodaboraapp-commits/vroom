defmodule VirtualStageWeb.AdminLive.Integrations do
  @moduledoc "Admin integrations: provider connection status and required secrets."

  use VirtualStageWeb, :live_view

  alias VirtualStage.Admin
  alias VirtualStageWeb.AdminComponents

  def mount(_params, _session, socket) do
    integrations = Admin.integration_status()

    {:ok,
     socket
     |> assign(:page_title, "Integration")
     |> assign(:integrations, integrations)
     |> assign(:live_count, Enum.count(integrations, &(&1.mode == :live)))
     |> assign(:simulated_count, Enum.count(integrations, &(&1.mode == :simulated)))}
  end

  def handle_event("logout", _params, socket), do: {:noreply, redirect(socket, to: "/logout")}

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
          <article
            :for={integration <- @integrations}
            class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100"
          >
            <div class="flex items-start justify-between gap-3">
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
                <p class="mt-1 truncate font-mono text-[10px] text-muted">
                  {integration.module_label}
                </p>
              </div>
            </div>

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
          </article>
        </div>

        <p class="mt-3 rounded-2xl bg-brand-cyan-soft px-3.5 py-2.5 text-[11px] leading-relaxed text-brand-cyan-deep ring-1 ring-brand-cyan/25">
          Live providers require their keys in the deploy environment
          (`config/runtime.exs`). Missing keys keep the safe dev simulators active;
          no secret is ever shown here.
        </p>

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
