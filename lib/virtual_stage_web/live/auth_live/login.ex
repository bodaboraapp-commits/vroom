defmodule VirtualStageWeb.AuthLive.Login do
  @moduledoc """
  Phone-OTP sign in. One Kenyan phone number, a 6 digit in-app/SMS code, then a
  signed session handoff to `SessionController` (LiveViews cannot write the
  session cookie themselves).
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Accounts, Firebase}
  alias VirtualStageWeb.PreviewComponents, as: PC
  alias VirtualStageWeb.UserAuth

  def mount(_params, _session, socket) do
    if socket.assigns[:current_user] do
      {:ok, push_navigate(socket, to: "/choose-role")}
    else
      {:ok,
       socket
       |> assign(:page_title, "Sign in")
       |> assign(:step, :phone)
       |> assign(:phone, "")
       |> assign(:otp, "")
       |> assign(:dev_code, nil)
       |> assign(:error, nil)
       |> assign(:agreed, true)
       |> assign(:submitting, false)
       |> assign(:auth_mode, if(Firebase.login_enabled?(), do: :firebase, else: :otp))
       |> assign(:firebase_config, Firebase.client_config() || %{})}
    end
  end

  def handle_event("firebase_login", %{"id_token" => id_token}, socket) do
    with {:ok, verified} <- Firebase.verify_id_token(id_token),
         user when not is_nil(user) <- Firebase.user_for_verified_token(verified) do
      token = UserAuth.login_token(user)

      {:noreply,
       redirect(socket,
         to: "/auth/confirm?token=#{URI.encode_www_form(token)}"
       )}
    else
      _ ->
        {:noreply,
         push_event(socket, "firebase_error", %{
           message: "Firebase could not verify that sign in. Please try again."
         })}
    end
  end

  def handle_event("use_sms", params, socket) do
    phone = Accounts.normalize_phone(params["phone"] || socket.assigns.phone)

    if Accounts.valid_phone?(phone) do
      case Accounts.send_otp(phone) do
        {:ok, code} ->
          {:noreply,
           socket
           |> assign(:auth_mode, :otp)
           |> assign(:step, :otp)
           |> assign(:phone, phone)
           |> assign(:dev_code, if(dev_mode?() or test_mode?(), do: code, else: nil))
           |> assign(:error, nil)}

        {:error, _reason} ->
          {:noreply,
           socket
           |> assign(:auth_mode, :otp)
           |> assign(:step, :phone)
           |> assign(:phone, phone)
           |> assign(:error, "SMS could not be sent. Try again in a moment.")}
      end
    else
      {:noreply,
       socket
       |> assign(:auth_mode, :otp)
       |> assign(:step, :phone)
       |> assign(:phone, phone)
       |> assign(:error, "Enter a valid Kenyan phone number.")}
    end
  end

  def handle_event("phone_changed", %{"phone" => phone}, socket) do
    {:noreply, socket |> assign(:phone, phone) |> assign(:error, nil)}
  end

  def handle_event("toggle_agree", _params, socket) do
    {:noreply, assign(socket, :agreed, not socket.assigns.agreed)}
  end

  def handle_event(
        "request_code",
        %{"phone" => _phone},
        %{assigns: %{agreed: false}} = socket
      ) do
    {:noreply, assign(socket, :error, "Tick the safety agreement before we send your code.")}
  end

  def handle_event("request_code", %{"phone" => phone}, socket) do
    phone = Accounts.normalize_phone(phone)

    socket =
      if Accounts.valid_phone?(phone) do
        case Accounts.send_otp(phone) do
          {:ok, code} ->
            socket
            |> assign(:step, :otp)
            |> assign(:phone, phone)
            |> assign(:dev_code, if(dev_mode?() or test_mode?(), do: code, else: nil))
            |> assign(:error, nil)

          {:error, _reason} ->
            assign(socket, :error, "We could not send a code to that number. Try again.")
        end
      else
        assign(socket, :error, "Enter a valid Kenyan number, e.g. +254 712 345 678.")
      end

    {:noreply, socket}
  end

  def handle_event("verify", %{"code" => code}, socket) do
    verify_code(socket, code)
  end

  def handle_event("otp_changed", %{"code" => code}, socket) do
    digits = String.replace(to_string(code), ~r/[^0-9]/, "") |> String.slice(0, 6)
    socket = assign(socket, :otp, digits)

    if Regex.match?(~r/^[0-9]{6}$/, digits) do
      verify_code(socket, digits)
    else
      {:noreply, socket}
    end
  end

  def handle_event("resend", _params, socket) do
    send(self(), :resend)
    {:noreply, assign(socket, :otp, "")}
  end

  def handle_event("change_phone", _params, socket) do
    {:noreply, socket |> assign(:step, :phone) |> assign(:error, nil)}
  end

  def handle_event("goto", %{"screen" => _screen}, socket) do
    {:noreply, socket}
  end

  defp verify_code(socket, code) do
    code = String.replace(to_string(code), ~r/[^0-9]/, "")

    case Accounts.verify_otp(socket.assigns.phone, code) do
      {:ok, user} ->
        token = UserAuth.login_token(user)
        {:noreply, redirect(socket, to: "/auth/confirm?token=#{URI.encode_www_form(token)}")}

      {:error, :invalid_code, attempts_left} ->
        {:noreply,
         socket
         |> assign(:otp, "")
         |> assign(:error, "That code is not right. #{attempts_left} attempts left.")}

      {:error, :too_many_attempts} ->
        {:noreply,
         socket
         |> assign(:step, :phone)
         |> assign(:error, "Too many attempts. Request a fresh code.")}

      {:error, :expired} ->
        {:noreply,
         socket
         |> assign(:step, :phone)
         |> assign(:error, "That code expired. Request a new one.")}

      {:error, _reason} ->
        {:noreply, assign(socket, :error, "Could not verify that code. Try again.")}
    end
  end

  def handle_info(:resend, socket) do
    case Accounts.send_otp(socket.assigns.phone) do
      {:ok, code} ->
        {:noreply,
         socket
         |> assign(:dev_code, if(dev_mode?() or test_mode?(), do: code, else: nil))
         |> assign(:error, nil)
         |> put_flash(:info, "A new code is on its way.")}

      {:error, _} ->
        {:noreply, assign(socket, :error, "Could not resend. Try again in a moment.")}
    end
  end

  defp dev_mode? do
    Application.get_env(:virtual_stage, :demo_mode, false) or
      Application.get_env(:virtual_stage, :dev_routes, false)
  end

  defp test_mode?, do: Mix.env() == :test

  def render(assigns) do
    ~H"""
    <div class="mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:max-w-none lg:grid lg:grid-cols-[1.08fr_1fr] lg:bg-[#0B1220] lg:shadow-none">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />
      <div class="rounded-b-[32px] bg-brand-cyan px-6 pt-8 pb-10 text-white shadow-sm lg:flex lg:flex-col lg:justify-center lg:rounded-none lg:px-14 lg:py-16 lg:shadow-none xl:px-20">
        <div class="flex items-center justify-between">
          <div class="flex items-center gap-2.5">
            <PC.brand_mark class="size-11 text-brand-cyan-deep lg:size-14" />
            <VirtualStageWeb.BrandComponents.wordmark class="text-xl text-white lg:text-2xl" />
          </div>

          <span class="rounded-full bg-white/20 px-3 py-1.5 text-xs font-semibold">
            Kenya · commuter rider share
          </span>
        </div>

        <h1 class="mt-6 font-display text-3xl leading-tight font-extrabold tracking-tight text-white lg:mt-10 lg:max-w-[520px] lg:text-5xl">
          Split the fuel.<br />Keep the good company.
        </h1>

        <p class="mt-2 max-w-[300px] text-sm leading-snug text-white/85 lg:mt-5 lg:max-w-[440px] lg:text-base lg:leading-relaxed">
          Swipe through verified drivers on your route, pick your exact seat
          and pay the driver directly at the stage.
        </p>

        <ul class="mt-8 hidden space-y-3 text-sm text-white/85 lg:block">
          <li class="flex items-start gap-3">
            <span class="mt-0.5 grid size-6 shrink-0 place-items-center rounded-full bg-white/20">
              <.icon name="hero-shield-check" class="size-3.5" />
            </span>
            Smile ID selfie verification and 4-digit handshake PINs.
          </li>

          <li class="flex items-start gap-3">
            <span class="mt-0.5 grid size-6 shrink-0 place-items-center rounded-full bg-white/20">
              <.icon name="hero-map" class="size-3.5" />
            </span>
            PostGIS route matching across 19 Nairobi stages.
          </li>

          <li class="flex items-start gap-3">
            <span class="mt-0.5 grid size-6 shrink-0 place-items-center rounded-full bg-white/20">
              <.icon name="hero-lock-closed" class="size-3.5" />
            </span>
            Zero escrow — fuel money goes straight to the driver's Lipa na Pochi.
          </li>
        </ul>

        <p class="mt-8 hidden text-xs text-white/50 lg:block">
          <a href="/" class="underline decoration-white/30 underline-offset-2">Vroom</a>
          ·
          <a href="/investors" class="underline decoration-white/30 underline-offset-2">Investors</a>
        </p>
      </div>

      <div class="-mt-4 flex-1 rounded-t-[32px] bg-white px-6 pt-7 pb-10 lg:-mt-0 lg:flex lg:flex-col lg:justify-center lg:rounded-none lg:px-14 lg:py-16 xl:px-20">
        <div class="lg:mx-auto lg:w-full lg:max-w-[440px]">
          <div :if={@auth_mode == :otp and @step == :phone} class="space-y-5">
            <div>
              <p class="text-xs font-semibold tracking-[0.16em] text-muted uppercase">
                Step 1 of 2
              </p>

              <h2 class="mt-1 font-display text-xl font-bold text-brand-slate">
                Enter your phone number
              </h2>

              <p class="mt-1 text-sm text-muted">
                We will text you a 6 digit code. Your number is only shared with a
                driver after a confirmed match.
              </p>
            </div>

            <form id="phone-form" phx-submit="request_code" class="space-y-4">
              <label class="block">
                <span class="mb-1.5 block text-xs font-semibold text-brand-slate">Phone number</span>
                <div class="flex h-14 items-center rounded-2xl border border-slate-200 bg-app-mist pl-3 pr-4 transition focus-within:border-brand-cyan focus-within:ring-2 focus-within:ring-brand-cyan/15">
                  <span class="flex h-full shrink-0 items-center gap-1.5 whitespace-nowrap">
                    <span class="grid h-6 w-7 place-items-center rounded-md bg-brand-cyan-soft text-[10px] font-extrabold tracking-[0.06em] text-brand-cyan-deep">
                      KE
                    </span>

                    <span class="font-display text-sm font-bold tabular-nums text-brand-slate">
                      +254
                    </span>
                  </span>
                  <span class="mx-3 h-6 w-px shrink-0 bg-slate-200" aria-hidden="true"></span>
                  <input
                    type="tel"
                    name="phone"
                    value={@phone}
                    phx-change="phone_changed"
                    inputmode="numeric"
                    autocomplete="tel-national"
                    placeholder="712 345 678"
                    aria-label="Phone number without the +254 country code"
                    class="h-full min-w-0 flex-1 border-0 bg-transparent p-0 text-base font-semibold tracking-wide tabular-nums text-brand-slate placeholder:font-medium placeholder:tracking-normal placeholder:text-slate-400 focus:ring-0"
                    required
                  />
                </div>
              </label>

              <label class="flex items-start gap-2.5 rounded-2xl bg-app-mist p-3 text-xs leading-relaxed text-muted ring-1 ring-slate-200">
                <input
                  type="checkbox"
                  checked={@agreed}
                  phx-click="toggle_agree"
                  required
                  aria-required="true"
                  aria-label="Agree to travel safely and pay the driver directly"
                  class="mt-0.5 size-4 shrink-0 rounded border-slate-300 text-brand-slate focus:ring-2 focus:ring-brand-cyan/30"
                />
                <span>
                  By continuing you agree to travel safely, verify the number plate at
                  the stage and pay fuel share directly to the Driver.
                </span>
              </label>

              <p :if={@error} class="text-sm font-medium text-rose-600">{@error}</p>

              <button
                type="submit"
                disabled={not @agreed}
                phx-disable-with="Sending code…"
                class="min-h-14 w-full rounded-full bg-brand-slate py-4 font-semibold text-white shadow-md transition active:scale-[0.98] disabled:opacity-50"
              >
                Send me a verification code
              </button>
            </form>
          </div>

          <div :if={@auth_mode == :otp and @step == :otp} class="space-y-5">
            <div>
              <p class="text-xs font-semibold tracking-[0.16em] text-muted uppercase">
                Step 2 of 2
              </p>

              <h2 class="mt-1 font-display text-xl font-bold text-brand-slate">
                Enter the 6 digit code
              </h2>

              <p class="mt-1 text-sm text-muted">
                Sent to <span class="font-semibold text-brand-slate">{@phone}</span>.
              </p>
            </div>

            <div
              :if={@dev_code}
              class="rounded-2xl bg-brand-cyan-soft px-3 py-2.5 text-sm text-brand-slate ring-1 ring-brand-cyan/25"
            >
              <span class="font-semibold">Dev mode:</span>
              your code is <span class="font-bold tabular-nums">{@dev_code}</span>
            </div>

            <form id="otp-form" phx-submit="verify" class="space-y-4">
              <input
                type="text"
                name="code"
                value={@otp}
                phx-change="otp_changed"
                inputmode="numeric"
                autocomplete="one-time-code"
                maxlength="6"
                pattern="[0-9]{6}"
                placeholder="••••••"
                class="min-h-16 w-full rounded-2xl border border-slate-200 bg-app-mist px-4 text-center font-display text-2xl font-bold tracking-[0.4em] text-brand-slate placeholder:tracking-[0.4em] focus:border-brand-cyan focus:ring-0"
                required
              />
              <p :if={@error} class="text-sm font-medium text-rose-600">{@error}</p>

              <button
                type="submit"
                phx-disable-with="Verifying…"
                class="min-h-14 w-full rounded-full bg-brand-slate py-4 font-semibold text-white shadow-md transition active:scale-[0.98]"
              >
                Verify and continue
              </button>
            </form>

            <div class="flex items-center justify-between text-sm">
              <button
                type="button"
                phx-click="change_phone"
                class="min-h-11 font-semibold text-brand-slate"
              >
                Use another number
              </button>

              <button
                type="button"
                phx-click="resend"
                class="min-h-11 font-semibold text-brand-cyan-deep"
              >
                Resend code
              </button>
            </div>
          </div>

          <div
            :if={@auth_mode == :firebase}
            id="firebase-rider-login"
            phx-hook="FirebaseLogin"
            data-firebase-config={Jason.encode!(@firebase_config)}
            class="space-y-5"
          >
            <div>
              <p class="text-xs font-semibold tracking-[0.16em] text-muted uppercase">
                Secure rider sign in
              </p>

              <h2 class="mt-1 font-display text-xl font-bold text-brand-slate">
                Continue with your phone
              </h2>

              <p class="mt-1 text-sm text-muted">
                Your number is only shared with a driver after a confirmed match.
              </p>
            </div>

            <div data-firebase-step="phone" class="space-y-4">
              <label class="block">
                <span class="mb-1.5 block text-xs font-semibold text-brand-slate">Phone number</span>
                <div class="flex h-14 items-center rounded-2xl border border-slate-200 bg-app-mist pl-3 pr-4 transition focus-within:border-brand-cyan focus-within:ring-2 focus-within:ring-brand-cyan/15">
                  <span class="flex h-full shrink-0 items-center gap-1.5 whitespace-nowrap">
                    <span class="grid h-6 w-7 place-items-center rounded-md bg-brand-cyan-soft text-[10px] font-extrabold tracking-[0.06em] text-brand-cyan-deep">
                      KE
                    </span>

                    <span class="font-display text-sm font-bold tabular-nums text-brand-slate">
                      +254
                    </span>
                  </span>
                  <span class="mx-3 h-6 w-px shrink-0 bg-slate-200" aria-hidden="true"></span>
                  <input
                    type="tel"
                    data-firebase-phone
                    inputmode="numeric"
                    autocomplete="tel-national"
                    placeholder="712 345 678"
                    aria-label="Phone number without the +254 country code"
                    class="h-full min-w-0 flex-1 border-0 bg-transparent p-0 text-base font-semibold tracking-wide tabular-nums text-brand-slate placeholder:font-medium placeholder:tracking-normal placeholder:text-slate-400 focus:ring-0"
                  />
                </div>
              </label>

              <label
                data-firebase-agree-wrap
                class="flex items-start gap-2.5 rounded-2xl bg-app-mist p-3 text-xs leading-relaxed text-muted ring-1 ring-slate-200"
              >
                <input
                  type="checkbox"
                  data-firebase-agree
                  checked
                  required
                  aria-required="true"
                  aria-label="Agree to travel safely and pay the driver directly"
                  class="mt-0.5 size-4 shrink-0 rounded border-slate-300 text-brand-slate focus:ring-2 focus:ring-brand-cyan/30"
                />
                <span>
                  By continuing you agree to travel safely, verify the number plate at
                  the stage and pay fuel share directly to the Driver.
                </span>
              </label>

              <p data-firebase-error class="hidden text-sm font-medium text-rose-600"></p>

              <button
                type="button"
                data-firebase-send
                disabled
                class="min-h-14 w-full rounded-full bg-brand-slate py-4 font-semibold text-white shadow-md transition active:scale-[0.98] disabled:opacity-50"
              >
                Send me a verification code
              </button>
            </div>

            <div data-firebase-step="otp" class="hidden space-y-4">
              <div>
                <p class="text-xs font-semibold tracking-[0.16em] text-muted uppercase">
                  Step 2 of 2
                </p>

                <h3 class="mt-1 font-display text-lg font-bold text-brand-slate">
                  Enter the 6 digit code
                </h3>

                <p class="mt-1 text-sm text-muted">
                  Sent to <span data-firebase-phone-label class="font-semibold text-brand-slate">your number</span>.
                </p>
              </div>

              <input
                type="text"
                data-firebase-code
                inputmode="numeric"
                autocomplete="one-time-code"
                maxlength="6"
                pattern="[0-9]{6}"
                placeholder="••••••"
                aria-label="Verification code"
                class="min-h-16 w-full rounded-2xl border border-slate-200 bg-app-mist px-4 text-center font-display text-2xl font-bold tracking-[0.4em] text-brand-slate placeholder:tracking-[0.4em] focus:border-brand-cyan focus:ring-0"
              />
              <p data-firebase-error class="hidden text-sm font-medium text-rose-600"></p>

              <button
                type="button"
                data-firebase-verify
                class="min-h-14 w-full rounded-full bg-brand-slate py-4 font-semibold text-white shadow-md transition active:scale-[0.98] disabled:opacity-50"
              >
                Verify and continue
              </button>

              <button
                type="button"
                data-firebase-change-phone
                class="min-h-11 w-full text-sm font-semibold text-brand-slate"
              >
                Use another number
              </button>
            </div>

            <p data-firebase-status class="text-center text-xs font-medium text-muted"></p>

            <div data-recaptcha-container class="mt-3 flex justify-center"></div>
          </div>

          <div class="mt-6 flex items-center justify-center gap-2 text-xs text-muted">
            <.icon name="hero-shield-check" class="size-4 #{@tone_cyan}" />
            Verified drivers · handshake PIN · zero-escrow payments
          </div>

          <p class="mt-4 text-center text-xs">
            <a
              href={~p"/admin/login"}
              class="font-semibold text-muted underline decoration-slate-300 underline-offset-2 transition hover:text-brand-slate"
            >
              Platform admin sign in
            </a>
          </p>
        </div>
      </div>
    </div>
    """
  end
end
