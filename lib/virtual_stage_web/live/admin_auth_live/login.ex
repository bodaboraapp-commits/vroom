defmodule VirtualStageWeb.AdminAuthLive.Login do
  @moduledoc """
  Dedicated platform-administrator entry point at `/admin/login`.

  The OTP machinery is the same as the commuter sign in, but only accounts with
  `role: :admin` are allowed through: the number is checked again on the signed
  `/auth/confirm` handoff, so a commuter OTP can never open the admin console.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.Accounts
  alias VirtualStageWeb.PreviewComponents, as: PC
  alias VirtualStageWeb.RoleRouting
  alias VirtualStageWeb.UserAuth

  def mount(_params, _session, socket) do
    case socket.assigns[:current_user] do
      %{role: :admin} ->
        {:ok, push_navigate(socket, to: "/admin")}

      %{} = user ->
        {:ok, push_navigate(socket, to: RoleRouting.home_path(user, socket.assigns[:role]))}

      nil ->
        {:ok,
         socket
         |> assign(:body_class, "bg-white")
         |> assign(:page_title, "Platform admin sign in")
         |> assign(:step, :phone)
         |> assign(:phone, "")
         |> assign(:otp, "")
         |> assign(:dev_code, nil)
         |> assign(:error, nil)
         |> assign(:dev?, demo_or_dev?() or admin_otp_demo?())}
    end
  end

  def handle_event("request_code", %{"phone" => phone}, socket) do
    phone = Accounts.normalize_phone(phone)

    socket =
      cond do
        not Accounts.valid_phone?(phone) ->
          assign(socket, :error, "Enter a valid Kenyan number, e.g. +254 700 000 001.")

        match?(%{role: :admin}, Accounts.get_user_by_phone(phone)) ->
          case Accounts.send_otp(phone) do
            {:ok, code} ->
              socket
              |> assign(:step, :otp)
              |> assign(:phone, phone)
              |> assign(:dev_code, if(dev_or_test?(), do: code, else: nil))
              |> assign(:error, nil)

            {:error, _reason} ->
              assign(socket, :error, "We could not send an admin code to that number. Try again.")
          end

        true ->
          assign(socket, :error, "That number is not authorised for platform admin access.")
      end

    {:noreply, socket}
  end

  def handle_event("verify", %{"code" => code}, socket) do
    case Accounts.verify_otp(socket.assigns.phone, code) do
      {:ok, %{role: :admin} = user} ->
        token = UserAuth.login_token(user)

        {:noreply,
         redirect(socket,
           to: "/auth/confirm?token=#{URI.encode_www_form(token)}&next=admin"
         )}

      {:ok, _user} ->
        {:noreply,
         socket
         |> assign(:otp, "")
         |> assign(:error, "That number is not authorised for platform admin access.")}

      {:error, :invalid_code, attempts_left} ->
        {:noreply,
         socket
         |> assign(:otp, "")
         |> assign(:error, "That code is not right. #{attempts_left} attempts left.")}

      {:error, :too_many_attempts} ->
        {:noreply,
         socket
         |> assign(:step, :phone)
         |> assign(:error, "Too many attempts. Request a fresh admin code.")}

      {:error, :expired} ->
        {:noreply,
         socket
         |> assign(:step, :phone)
         |> assign(:error, "That code expired. Request a new one.")}

      {:error, _reason} ->
        {:noreply, assign(socket, :error, "Could not verify that code. Try again.")}
    end
  end

  def handle_event("resend", _params, socket) do
    send(self(), :resend)
    {:noreply, assign(socket, :otp, "")}
  end

  def handle_event("change_phone", _params, socket) do
    {:noreply, socket |> assign(:step, :phone) |> assign(:error, nil)}
  end

  def handle_info(:resend, socket) do
    case Accounts.send_otp(socket.assigns.phone) do
      {:ok, code} ->
        {:noreply,
         socket
         |> assign(:dev_code, if(dev_or_test?(), do: code, else: nil))
         |> assign(:error, nil)
         |> put_flash(:info, "A new admin code is on its way.")}

      {:error, _} ->
        {:noreply, assign(socket, :error, "Could not resend. Try again in a moment.")}
    end
  end

  defp dev_or_test?, do: demo_or_dev?() or admin_otp_demo?() or Mix.env() == :test

  defp admin_otp_demo?, do: Application.get_env(:virtual_stage, :admin_otp_demo, false)

  defp demo_or_dev? do
    Application.get_env(:virtual_stage, :demo_mode, false) or
      Application.get_env(:virtual_stage, :dev_routes, false)
  end

  def render(assigns) do
    ~H"""
    <div class="min-h-[100dvh] w-full bg-white text-brand-slate">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />

      <div class="mx-auto grid min-h-[100dvh] w-full max-w-6xl lg:grid-cols-[1fr_490px]">
        <%!-- Operator panel (desktop) ------------------------------------------%>
        <aside class="relative hidden flex-col justify-between overflow-hidden border-r border-slate-100 bg-white px-10 py-12 lg:flex">
          <div class="pointer-events-none absolute -top-24 -right-24 size-80 rounded-full bg-brand-cyan/20 blur-3xl">
          </div>
          <div class="pointer-events-none absolute -bottom-24 -left-24 size-72 rounded-full bg-brand-cyan/10 blur-3xl">
          </div>

          <div class="relative flex items-center gap-3">
            <PC.brand_mark class="size-11" />
            <div>
              <VirtualStageWeb.BrandComponents.wordmark class="text-xl text-brand-slate" />
              <p class="mt-1 text-xs text-slate-400">Platform administration</p>
            </div>
          </div>

          <div class="relative max-w-md">
            <span class="inline-flex items-center gap-1.5 rounded-full bg-brand-cyan-soft px-3 py-1.5 text-xs font-semibold text-brand-cyan-deep ring-1 ring-brand-cyan/25">
              <.icon name="hero-shield-check" class="size-3.5" /> Internal tool
            </span>
            <h1 class="mt-5 font-display text-4xl leading-[1.05] font-extrabold tracking-tight text-brand-slate">
              Operate the platform.
            </h1>
            <p class="mt-3 text-sm leading-relaxed text-slate-600">
              Pricing controls, AI demand intelligence, dispute dossiers and route
              alerts live behind this door. Access is role-gated in the session and
              checked again on the sign-in handoff.
            </p>

            <ul class="mt-7 space-y-4 text-sm">
              <li class="flex items-start gap-3">
                <span class="grid size-9 shrink-0 place-items-center rounded-xl bg-brand-cyan-soft text-brand-cyan-deep ring-1 ring-brand-cyan/20">
                  <.icon name="hero-banknotes" class="size-4" />
                </span>
                <div>
                  <p class="font-semibold text-brand-slate">Dynamic pricing &amp; fees</p>
                  <p class="text-xs text-slate-500">Stage fees, launch credits and the AI toggle.</p>
                </div>
              </li>
              <li class="flex items-start gap-3">
                <span class="grid size-9 shrink-0 place-items-center rounded-xl bg-white/5 text-brand-cyan ring-1 ring-white/10">
                  <.icon name="hero-sparkles" class="size-4" />
                </span>
                <div>
                  <p class="font-semibold text-brand-slate">AI demand insights</p>
                  <p class="text-xs text-slate-500">
                    Route demand vs supply gaps and flagged bookings.
                  </p>
                </div>
              </li>
              <li class="flex items-start gap-3">
                <span class="grid size-9 shrink-0 place-items-center rounded-xl bg-white/5 text-brand-cyan ring-1 ring-white/10">
                  <.icon name="hero-identification" class="size-4" />
                </span>
                <div>
                  <p class="font-semibold text-brand-slate">Trust &amp; safety review</p>
                  <p class="text-xs text-slate-500">
                    KYC status, PIN lockouts and dispute timelines.
                  </p>
                </div>
              </li>
            </ul>
          </div>

          <p class="relative text-xs text-slate-400">
            Authorised Vroom personnel only. Sessions are renewed on sign in.
          </p>
        </aside>

        <%!-- Sign-in card -------------------------------------------------------%>
        <main class="flex flex-col justify-center bg-white px-5 py-10 text-brand-slate sm:px-8 lg:my-6 lg:mr-6 lg:rounded-[32px] lg:px-10">
          <div class="mx-auto w-full max-w-[400px]">
            <div class="mb-6 flex items-center gap-3 lg:hidden">
              <PC.brand_mark class="size-10" />
              <div>
                <VirtualStageWeb.BrandComponents.wordmark class="text-lg text-brand-slate" />
                <p class="mt-1 text-xs text-muted">Platform administration</p>
              </div>
            </div>

            <div class="rounded-[28px] bg-brand-cyan p-6 text-white shadow-cyan ring-1 ring-brand-cyan/30 sm:p-7">
              <div class="flex items-center gap-2.5">
                <span class="grid size-11 place-items-center rounded-2xl bg-white/20 text-white ring-1 ring-white/25">
                  <.icon name="hero-shield-check" class="size-5" />
                </span>
                <span class="rounded-full bg-white/15 px-3 py-1 text-[11px] font-bold tracking-[0.12em] text-white uppercase ring-1 ring-white/25">
                  Admin access
                </span>
              </div>

              <h2 class="mt-4 font-display text-2xl font-extrabold tracking-tight text-white">
                Admin sign in
              </h2>
              <p class="mt-1.5 text-sm leading-relaxed text-white/80">
                This entry point is for Vroom operators. Commuters should
                use the normal phone sign in.
              </p>

              <%!-- Phone step ---------------------------------------------------%>
              <div :if={@step == :phone} class="mt-6 space-y-4">
                <form id="admin-phone-form" phx-submit="request_code" class="space-y-3">
                  <label class="block" for="admin-phone">
                    <span class="mb-1.5 block text-xs font-semibold text-white/90">
                      Admin phone number
                    </span>
                    <div class="flex h-14 items-center rounded-2xl border border-white/40 bg-white pl-3 pr-4 transition focus-within:border-white focus-within:ring-2 focus-within:ring-white/30">
                      <span class="flex h-full shrink-0 items-center gap-1.5 whitespace-nowrap">
                        <span class="grid h-6 w-7 place-items-center rounded-md bg-brand-cyan-soft text-[10px] font-extrabold tracking-[0.06em] text-brand-cyan-deep">
                          KE
                        </span>
                        <span class="font-display text-sm font-bold tabular-nums text-brand-slate">+254</span>
                      </span>
                      <span class="mx-3 h-6 w-px shrink-0 bg-slate-200" aria-hidden="true"></span>
                      <input
                        id="admin-phone"
                        type="tel"
                        name="phone"
                        value={@phone}
                        inputmode="numeric"
                        autocomplete="tel-national"
                        placeholder="700 000 001"
                        aria-label="Admin phone number without the +254 country code"
                        class="h-full min-w-0 flex-1 border-0 bg-transparent p-0 text-base font-semibold tracking-wide tabular-nums text-brand-slate placeholder:font-medium placeholder:tracking-normal placeholder:text-slate-400 focus:ring-0"
                        required
                      />
                    </div>
                  </label>

                  <p :if={@error} class="text-sm font-medium text-rose-100">{@error}</p>

                  <button
                    type="submit"
                    phx-disable-with="Sending…"
                    class="min-h-13 w-full rounded-full bg-white py-3.5 font-display text-sm font-semibold text-brand-slate shadow-md transition hover:bg-white/90 active:scale-[0.98]"
                  >
                    Send admin code
                  </button>
                </form>

                <div
                  :if={@dev?}
                  class="rounded-2xl bg-white/15 px-3.5 py-3 text-xs leading-relaxed text-white ring-1 ring-white/25"
                >
                  <span class="font-semibold">Dev mode:</span>
                  the demo operator is <span class="font-bold tabular-nums">+254 700 000 001</span>
                  — the
                  6-digit code appears on the next step.
                </div>
              </div>

              <%!-- OTP step -----------------------------------------------------%>
              <div :if={@step == :otp} class="mt-6 space-y-4">
                <div>
                  <p class="text-xs font-semibold tracking-[0.16em] text-white/60 uppercase">
                    Step 2 of 2
                  </p>
                  <h3 class="mt-1 font-display text-lg font-bold text-white">
                    Enter the admin code
                  </h3>
                  <p class="mt-1 text-sm text-white/75">
                    Sent to <span class="font-semibold text-white">{@phone}</span>.
                  </p>
                </div>

                <div
                  :if={@dev_code}
                  class="rounded-2xl bg-white/15 px-3 py-2.5 text-sm text-white ring-1 ring-white/25"
                >
                  <span class="font-semibold">Dev mode:</span>
                  your admin code is <span class="font-bold tabular-nums">{@dev_code}</span>
                </div>

                <form id="admin-otp-form" phx-submit="verify" class="space-y-3">
                  <input
                    type="text"
                    name="code"
                    value={@otp}
                    inputmode="numeric"
                    autocomplete="one-time-code"
                    maxlength="6"
                    pattern="[0-9]{6}"
                    placeholder="••••••"
                    class="min-h-16 w-full rounded-2xl border border-white/40 bg-white px-4 text-center font-display text-2xl font-bold tracking-[0.4em] text-brand-slate placeholder:tracking-[0.4em] focus:border-white focus:ring-0"
                    required
                  />

                  <p :if={@error} class="text-sm font-medium text-rose-600">{@error}</p>

                  <button
                    type="submit"
                    phx-disable-with="Verifying…"
                    class="min-h-13 w-full rounded-full bg-callout-navy py-3.5 font-display text-sm font-semibold text-white shadow-md transition hover:brightness-110 active:scale-[0.98]"
                  >
                    Verify and open console
                  </button>
                </form>

                <div class="flex items-center justify-between text-sm">
                  <button
                    type="button"
                    phx-click="change_phone"
                    class="min-h-11 font-semibold text-white"
                  >
                    Use another number
                  </button>
                  <button
                    type="button"
                    phx-click="resend"
                    class="min-h-11 font-semibold text-white underline decoration-white/40 underline-offset-2"
                  >
                    Resend code
                  </button>
                </div>
              </div>

              <div class="mt-5 border-t border-white/20 pt-4 text-center text-xs text-white/75">
                Not a platform admin?
                <a
                  href={~p"/login"}
                  class="font-semibold text-white underline decoration-white/50 underline-offset-2"
                >
                  Commuter sign in
                </a>
              </div>
            </div>

            <p class="mt-4 flex items-center justify-center gap-1.5 text-[11px] text-slate-500">
              <.icon name="hero-lock-closed" class="size-3.5" />
              Admin-only entry · non-admin numbers are rejected server-side
            </p>
          </div>
        </main>
      </div>
    </div>
    """
  end
end
