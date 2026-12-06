defmodule VirtualStageWeb.AdminLive.Insights do
  @moduledoc """
  Admin AI operations center: route demand & supply-gap digest, flagged booking
  dispute dossiers and live route demand stats.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.Insights
  alias VirtualStageWeb.AdminComponents
  alias VirtualStageWeb.PreviewComponents, as: PC

  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(VirtualStage.PubSub, "admin:insights")
    end

    {:ok,
     socket
     |> assign(:page_title, "AI insights")
     |> assign(:stats, Insights.platform_stats())
     |> assign(:corridors, Insights.corridor_stats())
     |> assign(:flagged, Insights.flagged_bookings())
     |> assign(:digest, Insights.latest_daily_digest())
     |> assign(:generating, false)}
  end

  def handle_event("generate", _params, socket) do
    send(self(), :generate_digest)
    {:noreply, assign(socket, :generating, true)}
  end

  def handle_event("reissue_pin", %{"id" => id}, socket) do
    case VirtualStage.Transit.reissue_handshake_pin(id) do
      {:ok, _booking} ->
        {:noreply,
         socket
         |> assign(:flagged, Insights.flagged_bookings())
         |> put_flash(:info, "A new handshake PIN was issued to the traveller.")}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, "Could not reissue the PIN: #{inspect(reason)}")}
    end
  end

  def handle_event("resolve_pin_lock", %{"id" => id}, socket) do
    case VirtualStage.Transit.cancel_active_booking(:admin, id) do
      {:ok, _booking} ->
        {:noreply,
         socket
         |> assign(:flagged, Insights.flagged_bookings())
         |> put_flash(
           :info,
           "Match cancelled. The traveller was refunded and the seats reopened."
         )}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, "Could not resolve the match: #{inspect(reason)}")}
    end
  end

  def handle_info(:generate_digest, socket) do
    case Insights.generate_daily_digest(Date.utc_today()) do
      {:ok, _insight} ->
        {:noreply,
         socket
         |> assign(:digest, Insights.latest_daily_digest())
         |> assign(:generating, false)
         |> put_flash(:info, "Daily digest generated.")}

      {:error, _reason} ->
        {:noreply,
         socket
         |> assign(:generating, false)
         |> put_flash(:error, "Could not generate the digest.")}
    end
  end

  def handle_info({:dossier_ready, _booking_id, _dossier}, socket) do
    {:noreply, assign(socket, :flagged, Insights.flagged_bookings())}
  end

  def render(assigns) do
    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:mx-0 lg:min-h-[calc(100dvh-4rem)] lg:max-w-none lg:flex-1 lg:bg-transparent lg:p-4 xl:p-6">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />
      <div class="rounded-b-[32px] bg-brand-slate px-6 pt-6 pb-8 text-white shadow-sm lg:hidden">
        <div class="mt-4 flex items-start justify-between">
          <div>
            <p class="text-xs font-semibold tracking-[0.16em] text-brand-cyan uppercase">
              Admin Ã‚Â· AI ops
            </p>

            <h1 class="mt-1 font-display text-2xl font-extrabold">Demand intelligence</h1>
          </div>

          <span class="rounded-full bg-brand-cyan/15 px-3 py-2 text-[11px] font-semibold text-brand-cyan ring-1 ring-brand-cyan/25">
            AI ops
          </span>
        </div>
        <AdminComponents.admin_links active={:analytics} /> <AdminComponents.switch_view />
        <div class="mt-3 flex items-center justify-between text-[10px] text-white/35">
          <span>Admin console</span>
          <a href="/logout" class="font-semibold text-rose-300">Sign out</a>
        </div>

        <p class="mt-2 text-sm text-white/75">
          Synthesized from {@stats.unmatched_alerts} unmatched traveler searches, {@stats.open_trips} open stages and {@stats.active_rides} active rides.
        </p>
      </div>

      <div class="-mt-4 flex-1 rounded-t-[32px] bg-white px-5 pt-6 pb-8 lg:mx-0 lg:mt-0 lg:w-full lg:max-w-none lg:flex-1 lg:rounded-[28px] lg:px-6 lg:py-7 lg:shadow-lg xl:px-8">
        <section>
          <div class="flex items-center justify-between">
            <h2 class="font-display text-base font-bold text-brand-slate">Daily digest</h2>

            <button
              type="button"
              phx-click={if @generating, do: nil, else: "generate"}
              class="rounded-full bg-app-mist px-3 py-1.5 text-xs font-semibold text-brand-slate ring-1 ring-slate-200"
            >
              {if @generating, do: "GeneratingÃ¢â‚¬Â¦", else: "Refresh"}
            </button>
          </div>

          <div class="mt-3 rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100">
            <p :if={!@digest} class="text-sm text-muted">
              No digest yet. The Oban cron worker runs daily at 05:00 EAT; tap
              refresh to synthesize one now.
            </p>

            <div
              :if={@digest}
              class="prose prose-sm max-w-none text-sm leading-relaxed text-brand-slate"
            >
              <p class="text-xs font-semibold text-muted">
                {Date.to_iso8601(@digest.insight_date)} Ã‚Â· AI generated
              </p>

              <p class="mt-1 whitespace-pre-line">{@digest.summary_markdown}</p>
            </div>
          </div>
        </section>

        <section class="mt-5">
          <h2 class="font-display text-base font-bold text-brand-slate">Route demand vs supply</h2>

          <div
            :if={@corridors == []}
            class="mt-2 rounded-2xl bg-app-mist p-4 text-sm text-muted ring-1 ring-slate-100"
          >
            No unmatched searches in the next 48 hours.
          </div>

          <div class="mt-2 space-y-2">
            <div
              :for={corridor <- Enum.take(@corridors, 8)}
              class="flex items-center justify-between rounded-2xl bg-app-mist px-4 py-3 ring-1 ring-slate-100"
            >
              <div>
                <p class="text-sm font-semibold text-brand-slate">{corridor.name}</p>

                <p class="text-xs text-muted">
                  {corridor.demand} searches Ã‚Â· {corridor.supply} open stages
                </p>
              </div>

              <PC.status_pill
                label={"gap #{corridor.gap}"}
                tone={if(corridor.gap >= 3, do: :warning, else: :neutral)}
              />
            </div>
          </div>
        </section>

        <section class="mt-5">
          <h2 class="font-display text-base font-bold text-brand-slate">Flagged bookings</h2>

          <p class="text-xs text-muted">
            PIN lock or GPS anomaly Ã¢â‚¬â€ AI dispute dossier compiled for review.
          </p>

          <div
            :if={@flagged == []}
            class="mt-2 rounded-2xl bg-app-mist p-4 text-sm text-muted ring-1 ring-slate-100"
          >
            Nothing flagged. All meetups verified cleanly.
          </div>

          <div class="mt-2 space-y-3">
            <article
              :for={booking <- @flagged}
              class="rounded-2xl bg-app-mist p-4 ring-1 ring-slate-100"
            >
              <div class="flex items-start justify-between">
                <div>
                  <p class="text-sm font-semibold text-brand-slate">
                    {booking.traveler.full_name} Ã‚Â· {booking.trip.driver.full_name}
                  </p>

                  <p class="text-xs text-muted">
                    {booking.trip.origin_name} Ã¢â€ â€™ {booking.trip.destination_name} Ã‚Â·
                    PIN attempts {booking.pin_attempts}
                  </p>
                </div>

                <PC.status_pill
                  label={dossier_risk(booking.ai_dispute_dossier)}
                  tone={
                    if dossier_risk(booking.ai_dispute_dossier) == "high",
                      do: :warning,
                      else: :neutral
                  }
                />
              </div>

              <div
                :if={booking.ai_dispute_dossier}
                class="mt-2 rounded-xl bg-white p-3 text-xs leading-relaxed text-brand-slate ring-1 ring-slate-100"
              >
                <p>{booking.ai_dispute_dossier["timeline_summary"]}</p>

                <p class="mt-1 font-semibold text-brand-slate">
                  Action: {booking.ai_dispute_dossier["recommended_action"]}
                </p>
              </div>

              <div class="mt-3 flex flex-wrap gap-2">
                <button
                  type="button"
                  phx-click="reissue_pin"
                  phx-value-id={booking.id}
                  class="min-h-9 rounded-full bg-brand-slate px-3 text-[11px] font-bold text-white"
                >
                  Reissue PIN
                </button>

                <button
                  type="button"
                  phx-click="resolve_pin_lock"
                  phx-value-id={booking.id}
                  data-confirm="Cancel this match, refund the traveller and reopen the seats?"
                  class="min-h-9 rounded-full bg-rose-600 px-3 text-[11px] font-bold text-white"
                >
                  Cancel & refund
                </button>
              </div>

              <p :if={!booking.ai_dispute_dossier} class="mt-2 text-xs text-muted">
                Dossier generation queued.
              </p>
            </article>
          </div>
        </section>

        <a
          href="/admin"
          class="mt-6 block text-center text-xs font-semibold text-muted underline decoration-slate-300 underline-offset-2"
        >
          Back to dashboard
        </a>
      </div>
    </div>
    """
  end

  defp dossier_risk(nil), do: "pending"
  defp dossier_risk(%{"risk_level" => risk}), do: risk
  defp dossier_risk(_), do: "pending"
end
