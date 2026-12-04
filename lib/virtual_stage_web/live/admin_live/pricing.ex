defmodule VirtualStageWeb.AdminLive.Pricing do
  @moduledoc "Admin pricing: stage fees and launch-offer credits."

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Admin, Billing, Insights}
  alias VirtualStageWeb.AdminComponents

  @payment_filters [
    {:all, "All"},
    {:mpesa, "M-Pesa"},
    {:wallet, "Wallet"},
    {:credits, "Free credit"}
  ]

  @payment_status_filters [
    {:all, "All statuses"},
    {:pending_payment, "Awaiting payment"},
    {:pending_driver, "Awaiting driver"},
    {:accepted, "Accepted"},
    {:in_transit, "In transit"},
    {:completed, "Completed"},
    {:declined, "Declined"},
    {:cancelled, "Cancelled"}
  ]

  def mount(_params, _session, socket) do
    settings = Billing.get_settings()
    payments = Admin.recent_bookings(300)

    {:ok,
     socket
     |> assign(:page_title, "Pricing")
     |> assign(:settings, settings)
     |> assign(:form, to_form(Billing.change_settings(settings), as: :settings))
     |> assign(:stats, Insights.platform_stats())
     |> assign(:payment_query, "")
     |> assign(:payment_filter, :all)
     |> assign(:payment_filters, @payment_filters)
     |> assign(:payment_status_filter, :all)
     |> assign(:payment_status_filters, @payment_status_filters)
     |> assign(:payment_page, 1)
     |> assign(:all_payments, payments)
     |> assign(:payment_kpis, payment_kpis(payments))
     |> assign_payments_page()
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

  def handle_event("payment_search", %{"query" => query}, socket) do
    {:noreply,
     socket
     |> assign(:payment_query, query)
     |> assign(:payment_page, 1)
     |> assign_payments_page()}
  end

  def handle_event("payment_filter", %{"filter" => filter}, socket) do
    filter =
      case Enum.find(@payment_filters, fn {key, _label} -> Atom.to_string(key) == filter end) do
        {key, _label} -> key
        nil -> :all
      end

    {:noreply,
     socket
     |> assign(:payment_filter, filter)
     |> assign(:payment_page, 1)
     |> assign_payments_page()}
  end

  def handle_event("payment_status_filter", %{"status" => status}, socket) do
    status =
      case Enum.find(@payment_status_filters, fn {key, _label} ->
             Atom.to_string(key) == status
           end) do
        {key, _label} -> key
        nil -> :all
      end

    {:noreply,
     socket
     |> assign(:payment_status_filter, status)
     |> assign(:payment_page, 1)
     |> assign_payments_page()}
  end

  def handle_event("payment_page", %{"page" => page}, socket) do
    page =
      case Integer.parse(to_string(page)) do
        {value, _} -> value
        :error -> 1
      end

    {:noreply, socket |> assign(:payment_page, page) |> assign_payments_page()}
  end

  defp assign_payments_page(socket) do
    query = socket.assigns.payment_query

    rows =
      socket.assigns.all_payments
      |> Enum.filter(fn booking ->
        booking.payment_source not in [nil] or booking.status == :pending_payment
      end)
      |> Enum.filter(&payment_filter_match?(&1, socket.assigns.payment_filter))
      |> Enum.filter(&payment_status_match?(&1, socket.assigns.payment_status_filter))
      |> Enum.filter(fn booking ->
        AdminComponents.table_match?(query, [
          booking.traveler && booking.traveler.full_name,
          booking.traveler && booking.traveler.phone_number,
          booking.trip && booking.trip.origin_name,
          booking.trip && booking.trip.destination_name,
          payment_method_label(booking.payment_source),
          AdminComponents.status_label(booking.status),
          booking.id
        ])
      end)

    {visible, page, total_pages, total, from, to} =
      AdminComponents.paginate_table(rows, socket.assigns.payment_page)

    assign(socket,
      payment_rows: visible,
      payment_page: page,
      payment_total_pages: total_pages,
      payment_total: total,
      payment_from: from,
      payment_to: to
    )
  end

  defp payment_filter_match?(_payment, :all), do: true
  defp payment_filter_match?(payment, :mpesa), do: payment.payment_source == :mpesa_stk
  defp payment_filter_match?(payment, :wallet), do: payment.payment_source == :wallet
  defp payment_filter_match?(payment, :credits), do: payment.payment_source == :free_credit
  defp payment_status_match?(_payment, :all), do: true
  defp payment_status_match?(payment, status), do: payment.status == status

  defp payment_kpis(payments) do
    paid = Enum.filter(payments, &(&1.payment_source in [:wallet, :mpesa_stk]))

    collected =
      Enum.reduce(paid, Decimal.new("0.00"), fn booking, total ->
        Decimal.add(total, booking.traveler_fee_paid_kes || Decimal.new("0.00"))
      end)

    %{
      collected: collected,
      mpesa: Enum.count(payments, &(&1.payment_source == :mpesa_stk)),
      wallet: Enum.count(payments, &(&1.payment_source == :wallet)),
      credits: Enum.count(payments, &(&1.payment_source == :free_credit))
    }
  end

  defp payment_method_label(nil), do: "—"
  defp payment_method_label(:free_credit), do: "Free credit"
  defp payment_method_label(:wallet), do: "Wallet"
  defp payment_method_label(:mpesa_stk), do: "M-Pesa"
  defp payment_method_label(other), do: to_string(other)

  defp normalize(params) do
    Map.put(params, "launch_offer_active", params["launch_offer_active"] == "true")
  end

  def render(assigns) do
    ~H"""
    <AdminComponents.shell
      flash={@flash}
      active={:pricing}
      kicker="Admin · Payments"
      title="Payments"
      subtitle="The stage-fee ledger: what riders paid, how they paid and where the booking sits."
    >
      <:aside>
        <div class="grid grid-cols-3 gap-2">
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Collected</p>
            <p class="font-display text-sm font-bold tabular-nums">
              {AdminComponents.money(@payment_kpis.collected)}
            </p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">M-Pesa</p>
            <p class="font-display text-lg font-bold tabular-nums">{@payment_kpis.mpesa}</p>
          </div>
          <div class="rounded-2xl bg-white/10 px-3 py-2.5">
            <p class="text-xs text-white/60">Wallet</p>
            <p class="font-display text-lg font-bold tabular-nums">{@payment_kpis.wallet}</p>
          </div>
        </div>
      </:aside>

      <section class="grid grid-cols-2 gap-2.5 sm:grid-cols-4">
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">Collected</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-brand-slate">
            {AdminComponents.money(@payment_kpis.collected)}
          </p>
        </div>
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">M-Pesa payments</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-brand-cyan-deep">
            {@payment_kpis.mpesa}
          </p>
        </div>
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">Wallet payments</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-emerald-600">
            {@payment_kpis.wallet}
          </p>
        </div>
        <div class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
          <p class="text-[11px] font-semibold text-muted">Free credits used</p>
          <p class="font-display text-xl font-extrabold tabular-nums text-violet-600">
            {@payment_kpis.credits}
          </p>
        </div>
      </section>

      <section>
        <div class="flex flex-wrap items-center justify-between gap-2">
          <div class="flex flex-wrap items-center gap-2">
            <h2 class="font-display text-base font-bold text-brand-slate">Payments</h2>
            <AdminComponents.table_search
              query={@payment_query}
              placeholder="Search rider, route, method or status…"
              id="payments-table-search"
              event="payment_search"
            />
          </div>
          <div class="flex flex-wrap items-center gap-1.5">
            <button
              :for={{key, label} <- @payment_filters}
              type="button"
              phx-click="payment_filter"
              phx-value-filter={key}
              class={[
                "min-h-8 rounded-full px-3 text-[11px] font-semibold transition",
                @payment_filter == key && "bg-brand-slate text-white",
                @payment_filter != key &&
                  "bg-app-mist text-brand-slate ring-1 ring-slate-200 hover:bg-brand-cyan-soft"
              ]}
            >
              {label}
            </button>

            <select
              id="payment-status-filter"
              name="status"
              phx-change="payment_status_filter"
              aria-label="Filter payments by status"
              class="min-h-8 rounded-full border-0 bg-app-mist px-3 text-[11px] font-semibold text-brand-slate ring-1 ring-slate-200 focus:border-brand-cyan focus:ring-0"
            >
              <option
                :for={{key, label} <- @payment_status_filters}
                value={key}
                selected={@payment_status_filter == key}
              >
                {label}
              </option>
            </select>
          </div>
        </div>

        <div class="mt-3 overflow-x-auto rounded-2xl ring-1 ring-slate-100">
          <table id="admin-payments-table" class="w-full min-w-[900px] text-left text-xs">
            <thead class="bg-app-mist text-[10px] tracking-wide text-muted uppercase">
              <tr>
                <th scope="col" class="px-3 py-2 font-semibold">Date</th>
                <th scope="col" class="px-3 py-2 font-semibold">Rider</th>
                <th scope="col" class="px-3 py-2 font-semibold">Route</th>
                <th scope="col" class="px-3 py-2 font-semibold">Method</th>
                <th scope="col" class="px-3 py-2 font-semibold">Amount</th>
                <th scope="col" class="px-3 py-2 font-semibold">Status</th>
                <th scope="col" class="px-3 py-2 font-semibold">Reference</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-slate-100 bg-white">
              <tr :if={@payment_rows == []}>
                <td colspan="7" class="px-3 py-4 text-center text-muted">
                  {cond do
                    @payment_query != "" ->
                      "No payments match your search."

                    @payment_filter != :all or @payment_status_filter != :all ->
                      "No payments match this filter."

                    true ->
                      "No payments yet."
                  end}
                </td>
              </tr>
              <tr :for={payment <- @payment_rows} id={"admin-payment-#{payment.id}"}>
                <td class="px-3 py-2 text-muted">
                  {AdminComponents.short_time(payment.inserted_at)}
                </td>
                <td class="px-3 py-2">
                  <p class="font-semibold text-brand-slate">
                    {payment.traveler && payment.traveler.full_name}
                  </p>
                  <p class="text-[10px] text-muted">
                    {payment.traveler && payment.traveler.phone_number}
                  </p>
                </td>
                <td class="px-3 py-2 text-muted">
                  {if payment.trip,
                    do: "#{payment.trip.origin_name} → #{payment.trip.destination_name}",
                    else: "—"}
                </td>
                <td class="px-3 py-2 text-muted">{payment_method_label(payment.payment_source)}</td>
                <td class="px-3 py-2 tabular-nums text-brand-slate">
                  {AdminComponents.money(payment.traveler_fee_paid_kes)}
                </td>
                <td class="px-3 py-2">
                  <span class={AdminComponents.status_class(payment.status)}>
                    {AdminComponents.status_label(payment.status)}
                  </span>
                </td>
                <td class="truncate px-3 py-2 font-mono text-[10px] text-muted">
                  {payment.mpesa_checkout_request_id || String.slice(payment.id, 0, 8)}
                </td>
              </tr>
            </tbody>
          </table>
        </div>

        <AdminComponents.table_pagination
          page={@payment_page}
          total_pages={@payment_total_pages}
          total={@payment_total}
          id="payments-table-pagination"
          event="payment_page"
        />
      </section>
    </AdminComponents.shell>
    """
  end
end
