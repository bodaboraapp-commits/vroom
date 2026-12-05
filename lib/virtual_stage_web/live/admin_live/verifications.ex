defmodule VirtualStageWeb.AdminLive.Verifications do
  @moduledoc "Admin review queue for simulated AI driver verification."

  use VirtualStageWeb, :live_view

  alias VirtualStage.Verifications
  alias VirtualStageWeb.AdminComponents

  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(VirtualStage.PubSub, "driver_verifications")
      :timer.send_interval(10_000, self(), :db_refresh)
    end

    {:ok,
     socket
     |> assign(:page_title, "Verification")
     |> assign(:checking_id, nil)
     |> assign(:delete_confirm_id, nil)
     |> refresh()}
  end

  def handle_event("run_ai", %{"id" => id}, socket) do
    Process.send_after(self(), {:ai_review, id}, 1_300)
    {:noreply, assign(socket, :checking_id, id)}
  end

  def handle_event("approve", %{"id" => id}, socket) do
    verification = Verifications.get_verification!(id)

    case Verifications.approve(verification, socket.assigns.current_user) do
      {:ok, _} ->
        {:noreply,
         socket
         |> assign(:checking_id, nil)
         |> put_flash(:info, "#{verification.user.full_name} is now a verified driver.")
         |> refresh()}
    end
  end

  def handle_event("reject", %{"id" => id}, socket) do
    verification = Verifications.get_verification!(id)

    case Verifications.reject(
           verification,
           socket.assigns.current_user,
           "The AI reviewer could not match the ID, selfie, car plate or liveness check. Ask the driver to retry with clearer photos."
         ) do
      {:ok, _} ->
        {:noreply,
         socket
         |> assign(:checking_id, nil)
         |> put_flash(:info, "Verification rejected. The driver can retry.")
         |> refresh()}
    end
  end

  def handle_event("ask_delete", %{"id" => id}, socket) do
    {:noreply, assign(socket, :delete_confirm_id, id)}
  end

  def handle_event("cancel_delete", _params, socket) do
    {:noreply, assign(socket, :delete_confirm_id, nil)}
  end

  def handle_event("delete_docs", %{"id" => id}, socket) do
    verification = Verifications.get_verification!(id)

    case Verifications.delete_docs_for_user(verification.user_id) do
      {:ok, deleted, _user} ->
        {:noreply,
         socket
         |> assign(:delete_confirm_id, nil)
         |> assign(:checking_id, nil)
         |> put_flash(
           :info,
           "Deleted #{deleted} document submission(s) for #{verification.user.full_name}. They must verify again before driving."
         )
         |> push_navigate(to: "/admin/verifications")}

      {:error, _reason} ->
        {:noreply,
         socket
         |> assign(:delete_confirm_id, nil)
         |> put_flash(:error, "Could not delete those verification documents.")}
    end
  end

  def handle_info({:submitted, _verification}, socket), do: {:noreply, refresh(socket)}
  def handle_info({:reviewed, _verification}, socket), do: {:noreply, refresh(socket)}
  def handle_info({:docs_deleted, _user_id}, socket), do: {:noreply, refresh(socket)}
  def handle_info(:db_refresh, socket), do: {:noreply, refresh(socket)}

  def handle_info({:ai_review, id}, socket) do
    verification = Verifications.get_verification!(id)

    review = %{
      "id_match" => true,
      "face_match" => true,
      "plate_readable" => true,
      "liveness" => true,
      "id_value" => "National ID Â· Kenya",
      "vehicle_value" => verification.user.full_name,
      "notes" => "Simulated AI match: all four checks passed."
    }

    {:ok, _verification} = Verifications.save_ai_review(verification, review, 0.96)

    {:noreply,
     socket
     |> assign(:checking_id, nil)
     |> put_flash(:info, "AI verification complete. Review the findings and approve.")
     |> refresh()}
  end

  def handle_info(_message, socket), do: {:noreply, socket}

  defp refresh(socket) do
    socket
    |> assign(:stats, Verifications.stats())
    |> assign(:verifications, Verifications.list_verifications())
  end

  def render(assigns) do
    ~H"""
    <AdminComponents.shell
      flash={@flash}
      active={:verifications}
      kicker="Admin Â· Verification"
      title="Verification"
      subtitle="AI-assisted review of driver IDs, selfies, car plates and liveness."
    >
      <:aside>
        <div class="grid grid-cols-2 gap-2">
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Pending</p>

            <p class="font-display text-lg font-bold tabular-nums">{@stats.pending}</p>
          </div>

          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Approved</p>

            <p class="font-display text-lg font-bold tabular-nums">{@stats.approved}</p>
          </div>

          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Rejected</p>

            <p class="font-display text-lg font-bold tabular-nums">{@stats.rejected}</p>
          </div>

          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Total</p>

            <p class="font-display text-lg font-bold tabular-nums">{@stats.total}</p>
          </div>
        </div>
      </:aside>

      <div class="flex flex-wrap items-center justify-between gap-2">
        <h2 class="font-display text-base font-bold text-brand-slate">Driver submissions</h2>

        <span class="rounded-full bg-brand-cyan-soft px-3 py-1 text-[11px] font-semibold text-brand-cyan-deep">
          {length(@verifications)} submission(s)
        </span>
      </div>

      <div
        :if={@verifications == []}
        class="mt-3 rounded-2xl bg-app-mist p-8 text-center ring-1 ring-slate-100"
      >
        <div class="mx-auto grid size-12 place-items-center rounded-2xl bg-white text-brand-cyan-deep">
          <.icon name="hero-shield-check" class="size-6" />
        </div>

        <p class="mt-3 font-display text-sm font-bold text-brand-slate">No driver submissions yet</p>

        <p class="mt-1 text-xs text-muted">
          A driver's ID, selfie, car and liveness checks will appear here for AI review.
        </p>
      </div>

      <div class="mt-3 space-y-3">
        <article
          :for={verification <- @verifications}
          id={"verification-#{verification.id}"}
          class="overflow-hidden rounded-2xl bg-white ring-1 ring-slate-200"
        >
          <div class="flex flex-wrap items-start justify-between gap-3 border-b border-slate-100 p-4">
            <div class="flex min-w-0 items-center gap-3">
              <span class="grid size-10 shrink-0 place-items-center rounded-full bg-brand-slate font-display text-xs font-bold text-brand-cyan">
                {initials(verification.user.full_name)}
              </span>

              <div class="min-w-0">
                <p class="truncate text-sm font-bold text-brand-slate">
                  {verification.user.full_name || "Driver"}
                </p>

                <p class="truncate text-[11px] text-muted">
                  {verification.user.phone_number} Â· submitted {Calendar.strftime(
                    verification.submitted_at || verification.inserted_at,
                    "%d %b Â· %H:%M"
                  )}
                </p>
              </div>
            </div>

            <span class={[
              "rounded-full px-2.5 py-1 text-[10px] font-bold",
              verification.status == :pending && "bg-amber-50 text-amber-700 ring-1 ring-amber-200",
              verification.status == :approved &&
                "bg-emerald-50 text-emerald-700 ring-1 ring-emerald-200",
              verification.status == :rejected && "bg-rose-50 text-rose-700 ring-1 ring-rose-200"
            ]}>
              {status_label(verification.status)}
            </span>
          </div>

          <div class="grid grid-cols-2 gap-2 p-4 sm:grid-cols-4">
            <%= for {kind, label} <- [{"id-front", "ID front"}, {"id-back", "ID rear"}, {"selfie", "Selfie"}, {"car-plate", "Car + plate"}] do %>
              <a
                href={"/verifications/#{verification.id}/#{kind}"}
                target="_blank"
                rel="noopener"
                class="group relative overflow-hidden rounded-xl bg-app-mist ring-1 ring-slate-200"
              >
                <img
                  src={"/verifications/#{verification.id}/#{kind}"}
                  alt={label}
                  class="h-24 w-full object-cover transition group-hover:scale-105"
                />
                <span class="absolute inset-x-0 bottom-0 bg-slate-900/65 px-2 py-1 text-[9px] font-semibold text-white">
                  {label}
                </span>
              </a>
            <% end %>
          </div>

          <div class="flex flex-wrap items-center gap-2 px-4 pb-4 text-[11px]">
            <span class="rounded-full bg-app-mist px-2.5 py-1 font-semibold text-brand-slate">
              Head turns: {liveness_label(verification)}
            </span>

            <span class="rounded-full bg-app-mist px-2.5 py-1 font-semibold text-brand-slate">
              AI confidence: {confidence_label(verification)}
            </span>
          </div>

          <div :if={verification.status == :pending} class="border-t border-slate-100 bg-app-mist p-4">
            <div
              :if={@checking_id == verification.id}
              class="flex items-center gap-3 rounded-2xl bg-white p-4"
            >
              <span class="size-5 animate-spin rounded-full border-2 border-brand-cyan border-t-transparent"></span>
              <div>
                <p class="text-xs font-bold text-brand-slate">Simulated AI review runningâ€¦</p>

                <p class="mt-0.5 text-[11px] text-muted">Matching ID, selfie, plate and liveness.</p>
              </div>
            </div>

            <div :if={verification.ai_review == %{} && @checking_id != verification.id}>
              <button
                type="button"
                phx-click="run_ai"
                phx-value-id={verification.id}
                class="inline-flex min-h-10 items-center gap-2 rounded-xl bg-brand-slate px-4 text-xs font-bold text-white transition hover:brightness-110"
              >
                <.icon name="hero-sparkles" class="size-4 text-brand-cyan" /> Run AI verification
              </button>

              <p class="mt-1.5 text-[10px] text-muted">
                Simulation only â€” no external biometric service is called.
              </p>
            </div>

            <div
              :if={verification.ai_review != %{}}
              class="rounded-2xl bg-white p-3.5 ring-1 ring-slate-200"
            >
              <div class="flex items-center justify-between gap-2">
                <p class="flex items-center gap-1.5 text-xs font-bold text-brand-slate">
                  <.icon name="hero-sparkles" class="size-4 text-brand-cyan" /> AI findings
                </p>

                <span class="rounded-full bg-emerald-50 px-2 py-0.5 text-[10px] font-bold text-emerald-700">
                  Recommended approval
                </span>
              </div>

              <div class="mt-2 grid grid-cols-2 gap-1.5 text-[11px] text-slate-600 sm:grid-cols-4">
                <span>ID match âœ“</span> <span>Face match âœ“</span> <span>Plate readable âœ“</span>
                <span>Liveness âœ“</span>
              </div>

              <p class="mt-2 text-[11px] text-muted">
                Confidence {confidence_label(verification)} Â· compare the photos before approving.
              </p>

              <div class="mt-3 flex flex-wrap gap-2">
                <button
                  type="button"
                  phx-click="approve"
                  phx-value-id={verification.id}
                  phx-disable-with="Approvingâ€¦"
                  class="min-h-9 rounded-full bg-emerald-600 px-4 text-xs font-bold text-white"
                >
                  Approve driver
                </button>

                <button
                  type="button"
                  phx-click="reject"
                  phx-value-id={verification.id}
                  phx-disable-with="Rejectingâ€¦"
                  class="min-h-9 rounded-full bg-white px-4 text-xs font-bold text-rose-600 ring-1 ring-rose-200"
                >
                  Reject
                </button>
              </div>
            </div>
          </div>

          <div
            :if={verification.status != :pending}
            class="border-t border-slate-100 bg-white px-4 py-3 text-xs text-muted"
          >
            {if verification.status == :approved,
              do: "Approved by #{reviewer_name(verification)}. Driver badge is active.",
              else: "Rejected by #{reviewer_name(verification)}. Driver was asked to retry."}
          </div>

          <div class="flex flex-wrap items-center justify-between gap-2 border-t border-slate-100 bg-rose-50/40 px-4 py-3">
            <p class="text-[11px] text-rose-700">
              Removes ID, selfie, car and liveness docs and resets this driver's verification.
            </p>

            <div :if={@delete_confirm_id == verification.id} class="flex items-center gap-2">
              <button
                type="button"
                phx-click="cancel_delete"
                class="min-h-8 rounded-full bg-white px-3 text-[11px] font-semibold text-brand-slate ring-1 ring-slate-200"
              >
                Cancel
              </button>

              <button
                type="button"
                phx-click="delete_docs"
                phx-value-id={verification.id}
                phx-disable-with="DeletingÃ¢â‚¬Â¦"
                class="min-h-8 rounded-full bg-rose-600 px-3 text-[11px] font-bold text-white"
              >
                Confirm delete docs
              </button>
            </div>

            <button
              :if={@delete_confirm_id != verification.id}
              type="button"
              phx-click="ask_delete"
              phx-value-id={verification.id}
              class="min-h-8 rounded-full bg-white px-3 text-[11px] font-bold text-rose-700 ring-1 ring-rose-200"
            >
              Delete driver docs
            </button>
          </div>
        </article>
      </div>
    </AdminComponents.shell>
    """
  end

  defp status_label(:pending), do: "Pending AI review"
  defp status_label(:approved), do: "Approved"
  defp status_label(:rejected), do: "Rejected"

  defp initials(nil), do: "D"

  defp initials(name),
    do:
      name |> String.split() |> Enum.take(2) |> Enum.map_join(&String.first/1) |> String.upcase()

  defp liveness_label(%{liveness: %{"left" => true, "right" => true}}), do: "left + right passed"
  defp liveness_label(_), do: "not complete"

  defp confidence_label(%{ai_confidence: confidence}) when is_float(confidence),
    do: "#{round(confidence * 100)}%"

  defp confidence_label(_), do: "â€”"

  defp reviewer_name(%{reviewer: %{full_name: name}}) when is_binary(name) and name != "",
    do: name

  defp reviewer_name(_), do: "a Vroom reviewer"
end
