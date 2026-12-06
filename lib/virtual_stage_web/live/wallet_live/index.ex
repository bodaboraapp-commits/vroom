defmodule VirtualStageWeb.WalletLive.Index do
  @moduledoc """
  Wallet: KES balance, launch promo credits, append-only ledger and M-Pesa STK
  top up. Fuel money never touches this wallet; it only holds platform refunds
  and top ups.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Accounts, Billing, Impact, Integrations, Transit}
  alias VirtualStageWeb.PreviewComponents, as: PC

  def mount(_params, _session, socket) do
    user = socket.assigns.current_user

    if connected?(socket) do
      Phoenix.PubSub.subscribe(VirtualStage.PubSub, "wallet:#{user.id}")
    end

    {:ok,
     socket
     |> assign(:page_title, "Wallet")
     |> assign(:user, user)
     |> assign(:settings, Billing.get_settings())
     |> assign(:checkout, nil)
     |> assign(:amount, 500)
     |> assign(:payer_phone, user.saved_mpesa_phone || user.phone_number)
     |> assign(:error, nil)
     |> assign(:payments_live?, Integrations.payment_configured?())
     |> reload()}
  end

  def handle_event("set_amount", %{"amount" => amount}, socket) do
    case Integer.parse(amount) do
      {value, _} -> {:noreply, assign(socket, :amount, value)}
      :error -> {:noreply, socket}
    end
  end

  def handle_event("save_payer", %{"payer_phone" => phone}, socket) do
    case Accounts.save_mpesa_phone(socket.assigns.user, phone) do
      {:ok, user} ->
        {:noreply,
         socket
         |> assign(:user, user)
         |> assign(:payer_phone, user.saved_mpesa_phone)
         |> put_flash(:info, "Saved M-Pesa payer number.")}

      {:error, :invalid_phone} ->
        {:noreply,
         assign(socket, :error, "Enter a valid M-Pesa number, for example +254712345678.")}

      {:error, _} ->
        {:noreply, assign(socket, :error, "Could not save that payer number.")}
    end
  end

  def handle_event("clear_payer", _params, socket) do
    case Accounts.clear_mpesa_phone(socket.assigns.user) do
      {:ok, user} ->
        {:noreply,
         socket
         |> assign(:user, user)
         |> assign(:payer_phone, user.phone_number)
         |> put_flash(:info, "Payer number reset to your login number.")}

      {:error, _} ->
        {:noreply, assign(socket, :error, "Could not reset the payer number.")}
    end
  end

  def handle_event("topup", _params, socket) do
    case Billing.create_topup(
           socket.assigns.user,
           Decimal.new(socket.assigns.amount),
           socket.assigns.payer_phone
         ) do
      {:ok, checkout} ->
        {:noreply,
         socket
         |> assign(:checkout, checkout)
         |> assign(:error, nil)
         |> put_flash(:info, "STK push sent to #{socket.assigns.payer_phone}.")}

      {:error, :minimum_topup} ->
        {:noreply, assign(socket, :error, "Minimum top up is KES 10.")}

      {:error, :payments_not_configured} ->
        {:noreply,
         assign(
           socket,
           :error,
           "M-Pesa is not configured on this deployment. Add Daraja credentials first."
         )}

      {:error, _} ->
        {:noreply, assign(socket, :error, "Could not start the M-Pesa top up.")}
    end
  end

  def handle_event("check_mpesa", _params, socket) do
    if socket.assigns.checkout do
      Billing.reconcile_checkout(socket.assigns.checkout.checkout_request_id)
    end

    case socket.assigns.checkout &&
           Billing.get_checkout_request(socket.assigns.checkout.checkout_request_id) do
      %{status: :success} ->
        {:noreply,
         socket
         |> assign(:checkout, nil)
         |> assign(:error, nil)
         |> reload()
         |> put_flash(:info, "Payment received. Your wallet is updated.")}

      %{status: :failed} ->
        {:noreply,
         socket
         |> assign(:error, "M-Pesa reported that the payment failed. Try again.")}

      _ ->
        {:noreply, assign(socket, :error, "No confirmation yet. Check your phone.")}
    end
  end

  def handle_event("goto", %{"screen" => screen}, socket) do
    {:noreply, push_navigate(socket, to: nav_path(screen, socket.assigns.user))}
  end

  def handle_info({:wallet_updated, _user_id}, socket), do: {:noreply, reload(socket)}

  defp reload(socket) do
    user = Accounts.get_user(socket.assigns.user.id)

    socket
    |> assign(:user, user)
    |> assign(:transactions, Billing.list_transactions(user))
    |> assign(:summary, Billing.wallet_summary(user))
    |> assign(:impact, Impact.humanize_impact(user))
  end

  defp nav_path("wallet", _), do: "/wallet"
  defp nav_path("drive", _), do: "/driver"

  defp nav_path("ride", user) do
    case Transit.current_booking_for(user) do
      nil -> "/explore"
      booking -> "/rides/#{booking.id}"
    end
  end

  defp nav_path(_, _), do: "/explore"

  def render(assigns) do
    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:grid lg:min-h-[calc(100dvh-4rem)] lg:max-w-[1440px] lg:grid-cols-[380px_minmax(0,1fr)] lg:items-start lg:gap-6 lg:bg-transparent lg:p-6">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />
      <div class="rounded-b-[32px] bg-brand-cyan px-6 pt-6 pb-9 text-white shadow-sm lg:sticky lg:top-20 lg:col-start-1 lg:row-span-2 lg:max-h-[calc(100dvh-6rem)] lg:overflow-y-auto lg:rounded-[28px] lg:shadow-lg">
        <div class="mt-4 flex items-start justify-between">
          <div>
            <p class="text-xs font-semibold tracking-[0.16em] text-white/70 uppercase">Wallet</p>

            <h1 class="mt-1 font-display text-2xl font-extrabold">Your stage balance</h1>
          </div>

          <.link navigate="/settings" class="grid size-11 place-items-center rounded-full bg-white/20">
            <.icon name="hero-cog-6-tooth" class="size-5" />
          </.link>
        </div>

        <div class="mt-5 rounded-3xl bg-white/15 p-5 backdrop-blur">
          <p class="text-xs font-semibold tracking-[0.14em] text-white/70 uppercase">
            Available balance
          </p>

          <p class="mt-1 font-display text-4xl font-extrabold tabular-nums tracking-tight">
            KES {@summary.balance}
          </p>

          <div class="mt-4 grid grid-cols-2 gap-2">
            <div class="rounded-2xl bg-white/15 px-3 py-2.5">
              <p class="text-xs text-white/70">Free traveler swipes</p>

              <p class="font-display text-xl font-bold tabular-nums">
                {@summary.free_traveler_credits}
              </p>
            </div>

            <div class="rounded-2xl bg-white/15 px-3 py-2.5">
              <p class="text-xs text-white/70">Free driver matches</p>

              <p class="font-display text-xl font-bold tabular-nums">
                {@summary.free_driver_credits}
              </p>
            </div>
          </div>
        </div>
      </div>

      <div class="-mt-4 flex flex-1 flex-col rounded-t-[32px] bg-white px-5 pt-6 pb-28 lg:col-start-2 lg:row-start-1 lg:mx-auto lg:mt-0 lg:w-full lg:max-w-[860px] lg:rounded-[28px] lg:px-7 lg:pt-7 lg:shadow-lg">
        <section class="rounded-3xl bg-app-mist p-4 ring-1 ring-slate-100">
          <div class="flex items-center justify-between">
            <div>
              <p class="font-display text-sm font-bold text-brand-slate">Top up with M-Pesa</p>

              <p class="text-xs text-muted">
                {if @payments_live?,
                  do: "Booking fee balance, refunds and promos only.",
                  else: "M-Pesa is not configured in this environment."}
              </p>
            </div>

            <PC.status_pill
              label={if @payments_live?, do: "Lipa na M-Pesa", else: "Not configured"}
              tone={if @payments_live?, do: :cyan, else: :warning}
            />
          </div>

          <form
            id="payer-form"
            phx-submit="save_payer"
            class="mt-3 rounded-2xl bg-white p-3 ring-1 ring-slate-200"
          >
            <div class="flex items-center justify-between gap-2">
              <p class="text-[11px] font-semibold text-brand-slate">M-Pesa payer number</p>

              <button
                :if={@user.saved_mpesa_phone}
                type="button"
                phx-click="clear_payer"
                class="text-[10px] font-semibold text-muted underline underline-offset-2"
              >
                Reset
              </button>
            </div>

            <div class="mt-2 flex gap-2">
              <input
                type="tel"
                name="payer_phone"
                value={@payer_phone}
                placeholder="+254712345678"
                class="min-h-10 flex-1 rounded-xl border border-slate-200 bg-white px-3 text-sm font-semibold text-brand-slate focus:border-brand-cyan focus:ring-0"
              />
              <button
                type="submit"
                class="min-h-10 rounded-full bg-app-mist px-4 text-[11px] font-bold text-brand-slate ring-1 ring-slate-200"
              >
                Save
              </button>
            </div>

            <p class="mt-1.5 text-[10px] text-muted">
              STK pushes use this number. Reset returns to your login number.
            </p>
          </form>

          <form id="topup-form" phx-change="set_amount" phx-submit="topup" class="mt-3 space-y-3">
            <div class="flex gap-2">
              <button
                :for={amount <- [300, 500, 1000]}
                type="button"
                phx-click="set_amount"
                phx-value-amount={amount}
                class={[
                  "min-h-11 flex-1 rounded-full text-sm font-semibold ring-1 transition",
                  (@amount == amount && "bg-brand-cyan text-white ring-brand-cyan") ||
                    "bg-white text-brand-slate ring-slate-200"
                ]}
              >
                KES {amount}
              </button>
            </div>

            <input
              type="number"
              name="amount"
              value={@amount}
              min="10"
              step="10"
              class="min-h-12 w-full rounded-2xl border border-slate-200 bg-white px-4 text-base font-semibold text-brand-slate focus:border-brand-cyan focus:ring-0"
            />
            <button
              type="submit"
              phx-disable-with="Sending..."
              class="min-h-12 w-full rounded-full bg-brand-cyan py-3 text-sm font-bold text-white shadow-md"
            >
              Lipa Na M-Pesa
            </button>
          </form>

          <div :if={@checkout} class="mt-3 rounded-2xl bg-white p-3 ring-1 ring-slate-100">
            <p class="text-xs text-muted">
              STK push sent to <span class="font-semibold text-brand-slate">{@payer_phone}</span>.
              Enter your M-Pesa PIN on your phone.
            </p>

            <div class="mt-2 flex gap-2">
              <button
                type="button"
                phx-click="check_mpesa"
                phx-disable-with="Checking..."
                class="min-h-11 flex-1 rounded-full bg-app-mist py-2.5 text-sm font-semibold text-brand-slate ring-1 ring-slate-200"
              >
                Check status
              </button>
            </div>
          </div>

          <p :if={@error} class="mt-2 text-xs font-semibold text-rose-600">{@error}</p>
        </section>

        <section class="mt-5">
          <h2 class="font-display text-base font-bold text-brand-slate">Booking fee</h2>

          <div class="mt-2 flex gap-2">
            <div class="flex-1 rounded-2xl bg-app-mist p-3 ring-1 ring-slate-100">
              <p class="text-xs text-muted">Traveler</p>

              <p class="font-display text-lg font-bold text-brand-slate">
                KES {@settings.traveler_stage_fee_kes}
              </p>

              <p class="text-[11px] text-muted">per seat, paid once on match</p>
            </div>

            <div class="flex-1 rounded-2xl bg-app-mist p-3 ring-1 ring-slate-100">
              <p class="text-xs text-muted">Virtual stage</p>

              <p class="font-display text-lg font-bold text-brand-slate">
                KES {@settings.driver_stage_fee_kes}
              </p>

              <p class="text-[11px] text-muted">per activated stage, non-refundable</p>
            </div>
          </div>
        </section>

        <section
          id="eco-impact-widget"
          class="mt-5 rounded-3xl bg-brand-cyan-soft/70 p-4 ring-1 ring-brand-cyan/30"
        >
          <div class="flex items-center justify-between gap-2">
            <h2 class="font-display text-base font-bold text-brand-slate">Eco-impact</h2>

            <span class="inline-flex items-center gap-1 rounded-full bg-white px-2.5 py-1 text-[11px] font-semibold text-brand-cyan-deep ring-1 ring-brand-cyan/20">
              🌱 {Decimal.round(@impact.co2_saved_kg, 1)} kg CO₂
            </span>
          </div>

          <div class="mt-3 grid grid-cols-3 gap-2">
            <div class="rounded-2xl bg-white px-3 py-2.5 ring-1 ring-brand-cyan/15">
              <p class="text-[10px] font-semibold text-muted">
                CO₂ saved
              </p>

              <p class="font-display text-lg font-bold tabular-nums text-brand-slate">
                {Decimal.round(@impact.co2_saved_kg, 1)}
              </p>

              <p class="text-[10px] text-muted">kg</p>
            </div>

            <div class="rounded-2xl bg-white px-3 py-2.5 ring-1 ring-brand-cyan/15">
              <p class="text-[10px] font-semibold text-muted">Karura trees</p>

              <p class="font-display text-lg font-bold tabular-nums text-brand-slate">
                {@impact.trees_equivalent_label}
              </p>

              <p class="text-[10px] text-muted">equivalents</p>
            </div>

            <div class="rounded-2xl bg-white px-3 py-2.5 ring-1 ring-brand-cyan/15">
              <p class="text-[10px] font-semibold text-muted">Fuel saved</p>

              <p class="font-display text-lg font-bold tabular-nums text-brand-slate">
                {@impact.fuel_liters_saved}
              </p>

              <p class="text-[10px] text-muted">litres</p>
            </div>
          </div>

          <div class="mt-3">
            <div class="flex items-center justify-between text-[11px] text-muted">
              <span class="font-semibold text-brand-slate">Next Karura tree</span>
              <span>{@impact.kg_to_next_tree} kg to go - {@impact.next_tree_kg} kg target</span>
            </div>

            <div class="mt-1.5 h-2 overflow-hidden rounded-full bg-white ring-1 ring-brand-cyan/15">
              <div
                class="h-full rounded-full bg-brand-cyan transition-all"
                style={"width: #{@impact.tree_progress_percent}%"}
              >
              </div>
            </div>

            <p class="mt-1 text-[10px] text-muted">
              {@impact.cars_off_road} solo car(s) removed - 20 kg CO₂ saved = 1 Karura tree equivalent
            </p>
          </div>
        </section>

        <section class="mt-5 flex-1">
          <h2 class="font-display text-base font-bold text-brand-slate">Activity</h2>

          <div
            :if={@transactions == []}
            class="mt-2 rounded-2xl bg-app-mist p-4 text-sm text-muted ring-1 ring-slate-100"
          >
            No wallet activity yet. Top up or receive a declined-booking refund.
          </div>

          <div class="mt-2 space-y-2">
            <article
              :for={transaction <- @transactions}
              class="flex items-center justify-between rounded-2xl bg-app-mist px-4 py-3 ring-1 ring-slate-100"
            >
              <div>
                <p class="text-sm font-semibold text-brand-slate">
                  {transaction.description || label_for(transaction.type)}
                </p>

                <p class="text-xs text-muted">
                  {VirtualStageWeb.ViewModels.date_label(transaction.inserted_at)} - {VirtualStageWeb.ViewModels.time_hhmm(
                    transaction.inserted_at
                  )}
                </p>
              </div>

              <p class={[
                "font-display text-sm font-bold tabular-nums",
                (Decimal.negative?(transaction.amount_kes) && "text-rose-600") || "text-emerald-600"
              ]}>
                {if Decimal.negative?(transaction.amount_kes), do: "", else: "+"}{transaction.amount_kes}
              </p>
            </article>
          </div>
        </section>
      </div>

      <PC.bottom_nav
        active={if(to_string(@role) == "driver", do: :account, else: :wallet)}
        role={@role}
        badges={Transit.driver_nav_badges(@user)}
      />
    </div>
    """
  end

  defp label_for(:topup), do: "M-Pesa top up"
  defp label_for(:stage_fee_debit), do: "Booking fee"
  defp label_for(:decline_refund_credit), do: "Refund"
  defp label_for(_), do: "Wallet entry"
end
