defmodule VirtualStageWeb.KycLive.Verify do
  @moduledoc """
  Selfie KYC. In development a deterministic simulator is used; when Smile ID is
  configured the web SDK parameters are rendered and the page advances through
  the HMAC-verified `POST /webhooks/kyc` callback broadcast over PubSub.
  """

  use VirtualStageWeb, :live_view

  alias VirtualStage.Accounts
  alias VirtualStage.Services.Kyc
  alias VirtualStageWeb.PreviewComponents, as: PC

  def mount(params, _session, socket) do
    user = socket.assigns.current_user
    next = params["next"]

    if connected?(socket) do
      Phoenix.PubSub.subscribe(VirtualStage.PubSub, "kyc:#{user.id}")
    end

    {:ok,
     socket
     |> assign(:page_title, "Verify your identity")
     |> assign(:user, user)
     |> assign(:next, next)
     |> assign(:verification, verification_assigns(Kyc.verification_params(user)))
     |> assign(
       :simulated,
       Application.get_env(:virtual_stage, :services)[:kyc] == VirtualStage.Services.Kyc.Simulated
     )
     |> assign(:status, user.kyc_status)}
  end

  defp verification_assigns({:ok, params}), do: %{ok: true, params: params}
  defp verification_assigns({:error, reason}), do: %{ok: false, reason: reason}

  defp next_path(socket) do
    if socket.assigns[:next] == "driver", do: "/onboarding?role=driver", else: "/choose-role"
  end

  def handle_event("simulate", _params, socket) do
    case Accounts.apply_kyc_webhook(%{
           "user_id" => socket.assigns.user.id,
           "status" => "verified"
         }) do
      {:ok, user} ->
        {:noreply,
         socket
         |> assign(:user, user)
         |> assign(:status, :verified)
         |> put_flash(:info, "Selfie verified. You now carry the verified badge.")
         |> push_navigate(to: next_path(socket))}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "KYC simulator failed. Try again.")}
    end
  end

  def handle_event("goto", _params, socket), do: {:noreply, socket}

  def handle_info({:kyc_updated, user}, socket) do
    socket =
      socket
      |> assign(:user, user)
      |> assign(:status, user.kyc_status)

    if user.kyc_status == :verified do
      {:noreply,
       socket
       |> put_flash(:info, "Identity verified. Karibu Vroom!")
       |> push_navigate(to: next_path(socket))}
    else
      {:noreply, socket}
    end
  end

  def render(assigns) do
    ~H"""
    <div class="app-mobile-frame mx-auto flex min-h-[100dvh] w-full max-w-[430px] flex-col bg-app-mist shadow-2xl lg:my-6 lg:min-h-[calc(100dvh-4rem)] lg:max-w-[820px] lg:overflow-hidden lg:rounded-[28px] lg:shadow-lg">
      <VirtualStageWeb.UiFlash.flash_toasts flash={@flash} />
      <div class="rounded-b-[32px] bg-brand-cyan px-6 pt-8 pb-10 text-white shadow-sm">
        <div class="flex items-center justify-between">
          <PC.brand_mark class="size-11 text-brand-cyan-deep" />
          <span class="rounded-full bg-white/20 px-3 py-1.5 text-xs font-semibold">
            Trust & safety
          </span>
        </div>
        <h1 class="mt-6 font-display text-3xl leading-tight font-extrabold tracking-tight">
          Get the verified badge.
        </h1>
        <p class="mt-2 max-w-[310px] text-sm leading-snug text-white/85">
          A live selfie matched to your National ID or driving licence keeps the
          stage safe. Drivers must be verified before listing trips.
        </p>
      </div>

      <div class="-mt-4 flex-1 rounded-t-[32px] bg-white px-6 pt-7 pb-10">
        <div class="rounded-3xl bg-app-mist p-5 ring-1 ring-slate-100">
          <div class="flex items-center gap-3">
            <div class="grid size-12 place-items-center rounded-2xl bg-brand-cyan-soft text-brand-cyan-deep">
              <.icon name="hero-identification" class="size-6" />
            </div>
            <div>
              <h2 class="font-display text-base font-bold text-brand-slate">Selfie + ID match</h2>
              <p class="text-xs text-muted">Takes about 20 seconds · powered by Smile ID</p>
            </div>
          </div>

          <ul class="mt-4 space-y-2 text-sm text-brand-slate">
            <li class="flex items-start gap-2">
              <.icon name="hero-check" class="mt-0.5 size-4 text-brand-cyan-deep" />
              Bright light, no sunglasses or cap
            </li>
            <li class="flex items-start gap-2">
              <.icon name="hero-check" class="mt-0.5 size-4 text-brand-cyan-deep" />
              Hold the document flat and inside the frame
            </li>
            <li class="flex items-start gap-2">
              <.icon name="hero-check" class="mt-0.5 size-4 text-brand-cyan-deep" />
              The check is automated and usually instant
            </li>
          </ul>
        </div>

        <div
          :if={@status == :verified}
          class="mt-5 rounded-3xl bg-emerald-50 p-5 ring-1 ring-emerald-200"
        >
          <p class="flex items-center gap-2 font-display text-base font-bold text-emerald-700">
            <.icon name="hero-check-badge" class="size-5" /> You are verified
          </p>
          <p class="mt-1 text-sm text-emerald-800/80">
            Your badge now shows on every swipe card and stage listing.
          </p>
        </div>

        <div :if={@simulated and @status != :verified} class="mt-5 space-y-3">
          <div class="rounded-3xl bg-callout-navy p-5 text-white">
            <p class="flex items-center gap-2 text-xs font-semibold tracking-[0.16em] text-brand-cyan uppercase">
              <.icon name="hero-sparkles" class="size-4" /> Development simulator
            </p>
            <p class="mt-2 text-sm text-white/75">
              No Smile ID credentials are configured, so this button applies the
              same webhook code path the live provider uses.
            </p>
          </div>
          <button
            type="button"
            phx-click="simulate"
            phx-disable-with="Verifying…"
            class="min-h-14 w-full rounded-full bg-brand-slate py-4 font-semibold text-white shadow-md transition active:scale-[0.98]"
          >
            Simulate Smile ID approval
          </button>
        </div>

        <div :if={!@simulated} class="mt-5 space-y-3">
          <div :if={@verification.ok} class="rounded-3xl bg-app-mist p-5 ring-1 ring-slate-100">
            <p class="text-sm text-brand-slate">
              The Smile ID secure camera is starting. Complete the selfie check in
              the popup — this page updates automatically when the webhook lands.
            </p>
            <p class="mt-2 text-xs text-muted">
              Do not close this tab. Verification reference
              <span class="tabular-nums">{@verification.params[:ref]}</span>
            </p>
          </div>

          <div :if={!@verification.ok} class="rounded-3xl bg-amber-50 p-5 ring-1 ring-amber-200">
            <p class="text-sm font-semibold text-amber-800">Smile ID is not configured</p>
            <p class="mt-1 text-sm text-amber-800/80">
              Set SMILE_ID_API_KEY and SMILE_ID_PARTNER_ID to enable live selfie
              verification, or continue as a traveler without the trust badge.
            </p>
          </div>
        </div>

        <div class="mt-6 flex items-center gap-3">
          <.link
            navigate={if @next == "driver", do: "/onboarding?role=driver", else: "/choose-role"}
            class="min-h-12 flex-1 rounded-full bg-app-mist py-3 text-center text-sm font-semibold text-brand-slate ring-1 ring-slate-200"
          >
            Do this later
          </.link>
          <.link
            navigate="/auth/role?role=traveler"
            class="min-h-12 flex-1 rounded-full bg-brand-slate py-3 text-center text-sm font-semibold text-white"
          >
            Explore rides
          </.link>
        </div>
      </div>
    </div>
    """
  end
end
