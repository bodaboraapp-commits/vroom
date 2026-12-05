defmodule VirtualStageWeb.AdminLive.Integrations do
  @moduledoc "Admin integrations: provider connection status and required secrets."

  use VirtualStageWeb, :live_view

  alias VirtualStage.{Admin, Firebase, Integrations}
  alias VirtualStage.Integrations.{Health, IntegrationSetting}
  alias VirtualStageWeb.AdminComponents

  def mount(_params, _session, socket) do
    integrations = Admin.integration_status()

    {:ok,
     socket
     |> assign(:page_title, "Integration")
     |> assign(:integrations, integrations)
     |> assign(:live_count, Enum.count(integrations, &(&1.mode == :live)))
     |> assign(:sandbox_count, Enum.count(integrations, &(&1.mode == :sandbox)))
     |> assign(:test_results, %{})
     |> assign(:firebase_test_result, nil)
     |> assign_provider_settings()
     |> assign_firebase()}
  end

  def handle_event(
        "provider_form",
        %{"provider" => provider} = payload,
        socket
      )
      when provider in ["google_maps", "ai"] do
    params = Map.get(payload, "integration", %{})
    provider_atom = String.to_existing_atom(provider)

    if payload["action"] == "test" do
      result = Health.test(provider_atom, params)

      {:noreply,
       socket
       |> assign(:test_results, Map.put(socket.assigns.test_results, provider_atom, result))
       |> put_flash(
         if(result.status == :working, do: :info, else: :error),
         "#{provider_label(provider)}: #{result.message}"
       )}
    else
      save_provider(socket, provider_atom, params)
    end
  end

  def handle_event("test_integration", %{"provider" => provider}, socket)
      when provider in ["sms", "payments", "kyc", "push", "routing", "ai"] do
    key = String.to_existing_atom(provider)
    provider_atom = health_provider(key)
    result = Health.test(provider_atom)

    {:noreply,
     socket
     |> assign(:test_results, Map.put(socket.assigns.test_results, key, result))
     |> put_flash(
       if(result.status == :working, do: :info, else: :error),
       "#{provider_label(provider)}: #{result.message}"
     )}
  end

  def handle_event("test_firebase", _params, socket) do
    result = Health.test(:firebase)

    {:noreply,
     socket
     |> assign(:firebase_test_result, result)
     |> put_flash(
       if(result.status == :working, do: :info, else: :error),
       "Firebase: #{result.message}"
     )}
  end

  def handle_event("save_google_maps", %{"integration" => params}, socket) do
    save_provider(socket, :google_maps, params)
  end

  def handle_event("save_ai", %{"integration" => params}, socket) do
    save_provider(socket, :ai, params)
  end

  def handle_event("save_payments", %{"integration" => params}, socket) do
    case Integrations.update_integration_setting(:payments, params) do
      {:ok, _setting} ->
        {:noreply,
         socket
         |> assign_provider(:payments)
         |> refresh_integrations()
         |> put_flash(:info, "Safaricom Daraja credentials saved.")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply,
         socket
         |> assign(:payments_form, to_form(changeset, as: :integration))
         |> put_flash(:error, "Check the Daraja fields and try again.")}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "Could not save Daraja credentials.")}
    end
  end

  def handle_event(
        "activate_environment",
        %{"provider" => provider, "environment" => environment},
        socket
      )
      when provider in ["google_maps", "ai", "payments"] and
             environment in ["sandbox", "production"] do
    case Integrations.activate_environment(String.to_existing_atom(provider), environment) do
      {:ok, _setting} ->
        label = if environment == "sandbox", do: "Sandbox", else: "Production"

        {:noreply,
         socket
         |> assign_provider_settings()
         |> refresh_integrations()
         |> put_flash(:info, "#{provider_label(provider)} now uses #{label} credentials.")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Could not switch the active environment.")}
    end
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

  defp save_provider(socket, provider, params) do
    case Integrations.update_integration_setting(provider, params) do
      {:ok, _setting} ->
        {:noreply,
         socket
         |> assign_provider_settings()
         |> refresh_integrations()
         |> put_flash(:info, "#{provider_label(provider)} credentials saved.")}

      {:error, _reason} ->
        {:noreply,
         put_flash(socket, :error, "Could not save #{provider_label(provider)} credentials.")}
    end
  end

  defp assign_provider_settings(socket) do
    socket
    |> assign(:ai_vendors, Integrations.ai_vendors())
    |> assign_provider(:google_maps)
    |> assign_provider(:ai)
    |> assign_provider(:payments)
  end

  defp assign_provider(socket, provider) do
    prefix =
      case provider do
        :google_maps -> "google"
        :ai -> "ai"
        :payments -> "payments"
      end

    setting = Integrations.integration_setting(provider)
    form = to_form(IntegrationSetting.changeset(setting, %{}), as: :integration)

    key_status =
      if provider == :payments do
        Integrations.payment_key_status()
      else
        Integrations.key_status(provider)
      end

    socket
    |> assign(:"#{prefix}_setting", setting)
    |> assign(:"#{prefix}_form", form)
    |> assign(:"#{prefix}_key_status", key_status)
  end

  defp refresh_integrations(socket) do
    integrations = Admin.integration_status()

    socket
    |> assign(:integrations, integrations)
    |> assign(:live_count, Enum.count(integrations, &(&1.mode == :live)))
    |> assign(:sandbox_count, Enum.count(integrations, &(&1.mode == :sandbox)))
  end

  defp provider_label("google_maps"), do: "Google Maps"
  defp provider_label("ai"), do: "AI provider"
  defp provider_label("sms"), do: "Africa's Talking SMS"
  defp provider_label("payments"), do: "Safaricom Daraja"
  defp provider_label("kyc"), do: "Smile ID KYC"
  defp provider_label("push"), do: "Web Push"
  defp provider_label("routing"), do: "Google Maps"
  defp provider_label(_), do: "Provider"

  defp health_provider(:routing), do: :google_maps
  defp health_provider(provider), do: provider

  attr :provider, :string, required: true
  attr :title, :string, required: true
  attr :purpose, :string, required: true
  attr :form, :map, required: true
  attr :key_status, :map, required: true
  attr :ai?, :boolean, default: false
  attr :vendors, :list, default: []
  attr :single_env?, :boolean, default: false
  attr :test_result, :map, default: nil

  def provider_config_card(assigns) do
    ~H"""
    <details
      id={"#{@provider}-config-card"}
      class="group rounded-2xl bg-app-mist ring-1 ring-slate-100 transition open:bg-white open:ring-slate-200"
    >
      <summary class="flex cursor-pointer list-none items-start justify-between gap-3 p-3.5 [&::-webkit-details-marker]:hidden">
        <div class="min-w-0">
          <p class="flex flex-wrap items-center gap-1.5 text-sm font-bold text-brand-slate">
            {@title}
            <span class={[
              "rounded-full px-2 py-0.5 text-[10px] font-bold",
              @single_env? && @key_status.production && "bg-emerald-50 text-emerald-700",
              @single_env? && !@key_status.production && "bg-amber-50 text-amber-700",
              !@single_env? && @key_status.active == :production && "bg-emerald-50 text-emerald-700",
              !@single_env? && @key_status.active == :sandbox &&
                "bg-brand-cyan-soft text-brand-cyan-deep"
            ]}>
              <%= cond do %>
                <% @single_env? and @key_status.production -> %>
                  Configured
                <% @single_env? -> %>
                  Not configured
                <% @key_status.active == :production -> %>
                  Production active
                <% true -> %>
                  Sandbox active
              <% end %>
            </span>
          </p>

          <p class="mt-0.5 text-[11px] text-muted">{@purpose}</p>
        </div>

        <.icon
          name="hero-chevron-down"
          class="mt-0.5 size-4 shrink-0 text-slate-400 transition-transform group-open:rotate-180"
        />
      </summary>

      <div class="border-t border-slate-100 px-3.5 pt-3 pb-3.5">
        <div :if={!@single_env?} class="flex rounded-xl bg-app-mist p-1 ring-1 ring-slate-200">
          <button
            type="button"
            phx-click="activate_environment"
            phx-value-provider={@provider}
            phx-value-environment="sandbox"
            class={[
              "min-h-8 flex-1 rounded-lg px-3 text-[11px] font-bold transition",
              @key_status.active == :sandbox && "bg-white text-brand-slate shadow-sm",
              @key_status.active != :sandbox && "text-muted hover:text-brand-slate"
            ]}
          >
            Sandbox
          </button>

          <button
            type="button"
            phx-click="activate_environment"
            phx-value-provider={@provider}
            phx-value-environment="production"
            class={[
              "min-h-8 flex-1 rounded-lg px-3 text-[11px] font-bold transition",
              @key_status.active == :production && "bg-white text-brand-slate shadow-sm",
              @key_status.active != :production && "text-muted hover:text-brand-slate"
            ]}
          >
            Production
          </button>
        </div>

        <.form
          for={@form}
          id={"#{@provider}-form"}
          phx-submit="provider_form"
          class="mt-3 space-y-3"
        >
          <input type="hidden" name="provider" value={@provider} />
          <div class={["grid gap-3", !@single_env? && "sm:grid-cols-2"]}>
            <div :if={!@single_env?} class="rounded-xl bg-white p-3 ring-1 ring-slate-200">
              <div class="flex items-center justify-between gap-2">
                <p class="text-xs font-bold text-brand-slate">Sandbox</p>

                <span class={[
                  "rounded-full px-2 py-0.5 text-[10px] font-semibold",
                  @key_status.sandbox && "bg-emerald-50 text-emerald-700",
                  !@key_status.sandbox && "bg-app-mist text-muted"
                ]}>
                  {if @key_status.sandbox, do: "Key saved", else: "No key"}
                </span>
              </div>

              <div class="mt-2 grid gap-3 sm:grid-cols-2">
                <%= if @ai? do %>
                  <.input
                    field={@form[:sandbox_vendor]}
                    type="select"
                    label="Provider"
                    options={Enum.map(@vendors, &{&1.name, &1.id})}
                    prompt="Choose AI provider"
                    class="w-full rounded-lg border border-slate-200 bg-white px-3 py-2 text-xs text-brand-slate focus:border-brand-cyan focus:ring-0"
                  />
                <% end %>

                <.input
                  field={@form[:sandbox_key]}
                  id={"#{@provider}-sandbox-key"}
                  type="password"
                  label="Sandbox key"
                  placeholder={
                    if @key_status.sandbox,
                      do: "Leave blank to keep saved key",
                      else: "Sandbox API key"
                  }
                  autocomplete="off"
                  class="w-full rounded-lg border border-slate-200 bg-white px-3 py-2 font-mono text-xs text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
                />
                <%= if @ai? do %>
                  <.input
                    field={@form[:sandbox_base_url]}
                    id={"#{@provider}-sandbox-base-url"}
                    label="Sandbox base URL"
                    placeholder="https://api.openai.com/v1"
                    class="w-full rounded-lg border border-slate-200 bg-white px-3 py-2 text-xs text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
                  />
                  <.input
                    field={@form[:sandbox_model]}
                    id={"#{@provider}-sandbox-model"}
                    label="Sandbox model"
                    placeholder="gpt-4o-mini"
                    class="w-full rounded-lg border border-slate-200 bg-white px-3 py-2 text-xs text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
                  />
                <% end %>
              </div>
            </div>

            <div class="rounded-xl bg-white p-3 ring-1 ring-slate-200">
              <div class="flex items-center justify-between gap-2">
                <p class="text-xs font-bold text-brand-slate">
                  {if @single_env?, do: "Provider configuration", else: "Production"}
                </p>

                <span class={[
                  "rounded-full px-2 py-0.5 text-[10px] font-semibold",
                  @key_status.production && "bg-emerald-50 text-emerald-700",
                  !@key_status.production && "bg-app-mist text-muted"
                ]}>
                  {if @key_status.production, do: "Key saved", else: "No key"}
                </span>
              </div>

              <div class="mt-2 grid gap-3 sm:grid-cols-2">
                <%= if @ai? do %>
                  <.input
                    field={@form[:production_vendor]}
                    type="select"
                    label="Provider"
                    options={Enum.map(@vendors, &{&1.name, &1.id})}
                    prompt="Choose AI provider"
                    class="w-full rounded-lg border border-slate-200 bg-white px-3 py-2 text-xs text-brand-slate focus:border-brand-cyan focus:ring-0"
                  />
                <% end %>

                <.input
                  field={@form[:production_key]}
                  id={"#{@provider}-production-key"}
                  type="password"
                  label={if @single_env?, do: "API key", else: "Production key"}
                  placeholder={
                    if @key_status.production,
                      do: "Leave blank to keep saved key",
                      else: "Production API key"
                  }
                  autocomplete="off"
                  class="w-full rounded-lg border border-slate-200 bg-white px-3 py-2 font-mono text-xs text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
                />
                <%= if @ai? do %>
                  <.input
                    field={@form[:production_base_url]}
                    id={"#{@provider}-production-base-url"}
                    label={if @single_env?, do: "Base URL", else: "Production base URL"}
                    placeholder="https://api.openai.com/v1"
                    class="w-full rounded-lg border border-slate-200 bg-white px-3 py-2 text-xs text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
                  />
                  <.input
                    field={@form[:production_model]}
                    id={"#{@provider}-production-model"}
                    label={if @single_env?, do: "Model", else: "Production model"}
                    placeholder="gpt-4o-mini"
                    class="w-full rounded-lg border border-slate-200 bg-white px-3 py-2 text-xs text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
                  />
                <% end %>
              </div>
            </div>
          </div>

          <p class="text-[11px] text-muted">
            <%= if @single_env? do %>
              AI uses one production configuration. The key is encrypted at rest and never shown
              after saving.
            <% else %>
              The active environment controls which credentials the app uses. Keys are encrypted
              at rest and never shown after saving.
            <% end %>
          </p>
          <AdminComponents.integration_test_status result={@test_result} />
          <div class="flex flex-col gap-2 sm:flex-row">
            <button
              type="submit"
              name="action"
              value="test"
              id={"#{@provider}-test-button"}
              phx-disable-with="Testing…"
              class="inline-flex min-h-10 flex-1 items-center justify-center gap-1.5 rounded-xl bg-white px-3 text-xs font-semibold text-brand-slate ring-1 ring-slate-200 transition hover:bg-brand-cyan-soft"
            >
              <.icon name="hero-bolt" class="size-3.5 text-brand-cyan-deep" /> Test connection
            </button>

            <button
              type="submit"
              name="action"
              value="save"
              id={"#{@provider}-save-button"}
              phx-disable-with="Saving…"
              class="min-h-10 flex-1 rounded-xl bg-brand-slate px-3 text-xs font-semibold text-white"
            >
              Save {@title} credentials
            </button>
          </div>
        </.form>
      </div>
    </details>
    """
  end

  attr :form, :map, required: true
  attr :key_status, :map, required: true
  attr :test_result, :map, default: nil

  def payments_config_card(assigns) do
    ~H"""
    <details
      id="payments-config-card"
      class="group rounded-2xl bg-app-mist ring-1 ring-slate-100 transition open:bg-white open:ring-slate-200"
    >
      <summary class="flex cursor-pointer list-none items-start justify-between gap-3 p-3.5 [&::-webkit-details-marker]:hidden">
        <div class="min-w-0">
          <p class="flex flex-wrap items-center gap-1.5 text-sm font-bold text-brand-slate">
            Safaricom Daraja (M-Pesa)
            <span class={[
              "rounded-full px-2 py-0.5 text-[10px] font-bold",
              @key_status.active == :production && "bg-emerald-50 text-emerald-700",
              @key_status.active == :sandbox && "bg-amber-50 text-amber-700"
            ]}>
              {if @key_status.active == :production, do: "Production active", else: "Sandbox active"}
            </span>
          </p>

          <p class="mt-0.5 text-[11px] text-muted">
            STK Push for stage fees and wallet top-ups. Edit both environments; the toggle picks the live one.
          </p>
        </div>

        <.icon
          name="hero-chevron-down"
          class="mt-0.5 size-4 shrink-0 text-slate-400 transition-transform group-open:rotate-180"
        />
      </summary>

      <div class="border-t border-slate-100 px-3.5 pt-3 pb-3.5">
        <div class="flex rounded-xl bg-app-mist p-1 ring-1 ring-slate-200">
          <button
            type="button"
            id="payments-activate-sandbox"
            phx-click="activate_environment"
            phx-value-provider="payments"
            phx-value-environment="sandbox"
            class={[
              "flex-1 rounded-lg px-3 py-2 text-xs font-bold transition",
              @key_status.active == :sandbox && "bg-white text-brand-slate shadow-sm",
              @key_status.active != :sandbox && "text-muted hover:text-brand-slate"
            ]}
          >
            Sandbox · KES 1 test
          </button>

          <button
            type="button"
            id="payments-activate-production"
            phx-click="activate_environment"
            phx-value-provider="payments"
            phx-value-environment="production"
            class={[
              "flex-1 rounded-lg px-3 py-2 text-xs font-bold transition",
              @key_status.active == :production && "bg-white text-brand-slate shadow-sm",
              @key_status.active != :production && "text-muted hover:text-brand-slate"
            ]}
          >
            Production · real amount
          </button>
        </div>

        <p class="mt-2 rounded-xl bg-amber-50 px-3 py-2 text-[11px] leading-relaxed font-semibold text-amber-900 ring-1 ring-amber-200">
          In sandbox the app always charges <span class="font-bold">KES 1</span> to the traveler's
          M-Pesa number. In production it charges the actual booking amount to the traveler's phone.
        </p>

        <.form
          for={@form}
          id="payments-config-form"
          phx-submit="save_payments"
          class="mt-3 space-y-3"
        >
          <div class="grid gap-3 xl:grid-cols-2">
            <%= for env <- ["sandbox", "production"] do %>
              <section class="rounded-2xl bg-app-mist p-3.5 ring-1 ring-slate-100">
                <div class="flex items-center justify-between gap-2">
                  <p class="text-sm font-bold text-brand-slate">{String.capitalize(env)}</p>

                  <span class={[
                    "rounded-full px-2 py-0.5 text-[10px] font-bold",
                    @key_status[:"#{env}"] && "bg-emerald-50 text-emerald-700",
                    !@key_status[:"#{env}"] && "bg-rose-50 text-rose-600"
                  ]}>
                    {if @key_status[:"#{env}"], do: "Ready", else: "Incomplete"}
                  </span>
                </div>

                <div class="mt-3 grid gap-2 sm:grid-cols-2">
                  <.input
                    field={@form[:"#{env}_key"]}
                    id={"payments-#{env}-key"}
                    type="password"
                    label="Consumer key"
                    placeholder="Leave blank to keep saved"
                    autocomplete="off"
                    class="w-full rounded-lg border border-slate-200 bg-white px-3 py-2 font-mono text-xs text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
                  />
                  <.input
                    field={@form[:"#{env}_secret"]}
                    id={"payments-#{env}-secret"}
                    type="password"
                    label="Consumer secret"
                    placeholder="Leave blank to keep saved"
                    autocomplete="off"
                    class="w-full rounded-lg border border-slate-200 bg-white px-3 py-2 font-mono text-xs text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
                  />
                  <.input
                    field={@form[:"#{env}_passkey"]}
                    id={"payments-#{env}-passkey"}
                    type="password"
                    label="Passkey"
                    placeholder="Leave blank to keep saved"
                    autocomplete="off"
                    class="w-full rounded-lg border border-slate-200 bg-white px-3 py-2 font-mono text-xs text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
                  />
                  <.input
                    field={@form[:"#{env}_shortcode"]}
                    id={"payments-#{env}-shortcode"}
                    label="Business shortcode"
                    placeholder="7084729"
                    class="w-full rounded-lg border border-slate-200 bg-white px-3 py-2 font-mono text-xs text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
                  />
                  <.input
                    field={@form[:"#{env}_party_b"]}
                    id={"payments-#{env}-party-b"}
                    label="Party B / Till number"
                    placeholder="5145977"
                    class="w-full rounded-lg border border-slate-200 bg-white px-3 py-2 font-mono text-xs text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0"
                  />
                  <.input
                    field={@form[:"#{env}_transaction_type"]}
                    id={"payments-#{env}-transaction-type"}
                    type="select"
                    label="Transaction type"
                    prompt="Choose type"
                    options={[
                      {"PayBill (CustomerPayBillOnline)", "CustomerPayBillOnline"},
                      {"Buy Goods (CustomerBuyGoodsOnline)", "CustomerBuyGoodsOnline"}
                    ]}
                    class="w-full rounded-lg border border-slate-200 bg-white px-3 py-2 text-xs text-brand-slate focus:border-brand-cyan focus:ring-0"
                  />
                  <.input
                    field={@form[:"#{env}_callback_url"]}
                    id={"payments-#{env}-callback-url"}
                    label="Callback URL"
                    placeholder="https://vroom.komiuta.com/webhooks/mpesa"
                    class="w-full rounded-lg border border-slate-200 bg-white px-3 py-2 text-xs text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0 sm:col-span-2"
                  />
                  <.input
                    field={@form[:"#{env}_base_url"]}
                    id={"payments-#{env}-base-url"}
                    label="Base URL"
                    placeholder={
                      if env == "sandbox",
                        do: "https://sandbox.safaricom.co.ke",
                        else: "https://api.safaricom.co.ke"
                    }
                    class="w-full rounded-lg border border-slate-200 bg-white px-3 py-2 text-xs text-brand-slate placeholder:text-slate-400 focus:border-brand-cyan focus:ring-0 sm:col-span-2"
                  />
                </div>
              </section>
            <% end %>
          </div>

          <AdminComponents.integration_test_status result={@test_result} />

          <div class="flex flex-col gap-2 sm:flex-row">
            <button
              type="button"
              id="payments-test-button"
              phx-click="test_integration"
              phx-value-provider="payments"
              class="inline-flex min-h-10 flex-1 items-center justify-center gap-1.5 rounded-xl bg-white px-3 text-xs font-semibold text-brand-slate ring-1 ring-slate-200 transition hover:bg-brand-cyan-soft"
            >
              <.icon name="hero-bolt" class="size-3.5 text-brand-cyan-deep" /> Test connection
            </button>

            <button
              type="submit"
              id="payments-save-button"
              phx-disable-with="Saving…"
              class="min-h-10 flex-1 rounded-xl bg-brand-slate px-3 text-xs font-semibold text-white"
            >
              Save Daraja credentials
            </button>
          </div>
        </.form>
      </div>
    </details>
    """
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
            <p class="text-xs text-white/60">Sandbox</p>

            <p class="font-display text-lg font-bold tabular-nums">{@sandbox_count}</p>
          </div>
        </div>
      </:aside>

      <section>
        <div class="flex flex-wrap items-center justify-between gap-2">
          <h2 class="font-display text-base font-bold text-brand-slate">Provider connections</h2>

          <span class="rounded-full bg-app-mist px-2.5 py-1 text-[11px] font-semibold text-muted ring-1 ring-slate-200">
            Save stores credentials · Test checks the live connection
          </span>
        </div>

        <div class="mt-3 space-y-2.5">
          <details
            :for={integration <- Enum.reject(@integrations, &(&1.key in [:routing, :ai, :payments]))}
            class="group rounded-2xl bg-app-mist ring-1 ring-slate-100 transition open:bg-white open:ring-slate-200"
          >
            <summary class="flex cursor-pointer list-none items-start justify-between gap-3 p-3.5 [&::-webkit-details-marker]:hidden">
              <div class="min-w-0">
                <p class="flex items-center gap-1.5 text-sm font-bold text-brand-slate">
                  {integration.name}
                  <span class={[
                    "rounded-full px-2 py-0.5 text-[10px] font-bold",
                    (integration.mode == :live && "bg-emerald-50 text-emerald-700") ||
                      (integration.mode == :sandbox && "bg-amber-50 text-amber-700") ||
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
                  <.icon name={if(set?, do: "hero-check", else: "hero-minus")} class="size-2.5" /> {env}
                </span>
              </div>

              <div class="mt-3 flex flex-wrap items-center justify-between gap-2">
                <button
                  type="button"
                  id={"test-provider-#{integration.key}"}
                  phx-click="test_integration"
                  phx-value-provider={integration.key}
                  class="inline-flex min-h-8 items-center gap-1.5 rounded-lg bg-white px-3 text-[11px] font-semibold text-brand-slate ring-1 ring-slate-200 transition hover:bg-brand-cyan-soft"
                >
                  <.icon name="hero-bolt" class="size-3.5 text-brand-cyan-deep" /> Test connection
                </button>
                <span class="text-[10px] text-muted">Uses the deploy environment credentials</span>
              </div>
              <AdminComponents.integration_test_status result={@test_results[integration.key]} />
            </div>
          </details>
        </div>

        <div class="mt-2.5 space-y-2.5">
          <.provider_config_card
            provider="google_maps"
            title="Google Maps / Directions"
            purpose="Places search and corridor polylines. Sandbox and production keys are kept separately."
            form={@google_form}
            key_status={@google_key_status}
            test_result={@test_results[:google_maps]}
          />
          <.provider_config_card
            provider="ai"
            title="AI provider"
            purpose="Fuel advisor, NL search, chat guard, digests and dossiers. OpenAI-compatible sandbox and production endpoints."
            form={@ai_form}
            key_status={@ai_key_status}
            vendors={@ai_vendors}
            single_env?={true}
            ai?
            test_result={@test_results[:ai]}
          />
          <.payments_config_card
            form={@payments_form}
            key_status={@payments_key_status}
            test_result={@test_results[:payments]}
          />
        </div>
        <details
          id="firebase-integration-card"
          class="group rounded-2xl bg-app-mist ring-1 ring-slate-100 transition open:bg-white open:ring-slate-200"
        >
          <summary class="flex cursor-pointer list-none items-start justify-between gap-3 p-3.5 [&::-webkit-details-marker]:hidden">
            <div class="min-w-0">
              <p class="flex flex-wrap items-center gap-1.5 text-sm font-bold text-brand-slate">
                Firebase rider login
                <span class={[
                  "rounded-full px-2 py-0.5 text-[10px] font-bold",
                  @firebase_ready? && "bg-emerald-50 text-emerald-700",
                  !@firebase_ready? && "bg-amber-50 text-amber-700"
                ]}>
                  {if @firebase_ready?, do: "Active", else: "Configured for production"}
                </span>
              </p>

              <p class="mt-0.5 text-[11px] text-muted">
                Production phone authentication. Development and demo mode keep the console OTP.
              </p>
            </div>

            <.icon
              name="hero-chevron-down"
              class="mt-0.5 size-4 shrink-0 text-slate-400 transition-transform group-open:rotate-180"
            />
          </summary>

          <div class="border-t border-slate-100 px-3.5 pt-3 pb-3.5">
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
              <AdminComponents.integration_test_status result={@firebase_test_result} />
              <div class="mt-4 flex flex-col gap-2 sm:flex-row">
                <button
                  type="button"
                  id="test-firebase-button"
                  phx-click="test_firebase"
                  phx-disable-with="Testing…"
                  class="inline-flex min-h-11 flex-1 items-center justify-center gap-1.5 rounded-xl bg-white px-3 text-sm font-semibold text-brand-slate ring-1 ring-slate-200 transition hover:bg-brand-cyan-soft"
                >
                  <.icon name="hero-bolt" class="size-4 text-brand-cyan-deep" /> Test saved connection
                </button>

                <button
                  type="submit"
                  phx-disable-with="Saving…"
                  class="min-h-11 flex-1 rounded-xl bg-brand-slate py-2.5 text-sm font-semibold text-white"
                >
                  Save Firebase settings
                </button>
              </div>
            </.form>

            <p class="mt-3 rounded-2xl bg-brand-cyan-soft px-3.5 py-2.5 text-[11px] leading-relaxed text-brand-cyan-deep ring-1 ring-brand-cyan/25">
              The browser receives only the public Web SDK config. Phoenix verifies Firebase ID tokens
              against Google's rotating keys before creating a session; the service-account secret is
              used only for privileged admin operations and should also be provided as
              <span class="font-mono">FIREBASE_SERVICE_ACCOUNT_JSON</span>
              in production.
            </p>
          </div>
        </details>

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

  defp mode_label(:live), do: "Live"
  defp mode_label(:sandbox), do: "Sandbox"
  defp mode_label(:missing), do: "missing"
  defp mode_label(_), do: "unknown"
end
