defmodule VirtualStage.Integrations do
  @moduledoc """
  Integration configuration that admins can manage safely from the console.
  """

  import Ecto.Query, warn: false

  alias VirtualStage.Crypto
  alias VirtualStage.Integrations.{FirebaseSetting, IntegrationSetting}
  alias VirtualStage.Repo

  @required_public_fields [
    :project_id,
    :web_api_key,
    :auth_domain,
    :app_id
  ]

  def get_firebase_setting do
    Repo.one(from s in FirebaseSetting, order_by: [asc: s.inserted_at], limit: 1)
  end

  def firebase_setting do
    get_firebase_setting() || %FirebaseSetting{}
  end

  @doc """
  Configuration exposed to the browser. Never includes a service-account secret.
  Returns `nil` until the admin has completed the required public fields.
  """
  def public_firebase_config do
    case get_firebase_setting() do
      %FirebaseSetting{enabled: true} = setting ->
        if Enum.all?(@required_public_fields, &present?(Map.get(setting, &1))) do
          %{
            apiKey: setting.web_api_key,
            authDomain: setting.auth_domain,
            projectId: setting.project_id,
            storageBucket: setting.storage_bucket,
            messagingSenderId: setting.messaging_sender_id,
            appId: setting.app_id,
            measurementId: setting.measurement_id,
            recaptchaSiteKey: setting.recaptcha_site_key
          }
          |> Enum.reject(fn {_key, value} -> value in [nil, ""] end)
          |> Map.new()
        end

      _ ->
        nil
    end
  end

  def firebase_public_configured?, do: not is_nil(public_firebase_config())

  def service_account_configured? do
    present?(System.get_env("FIREBASE_SERVICE_ACCOUNT_JSON")) or
      case get_firebase_setting() do
        %FirebaseSetting{service_account_encrypted: encrypted} when is_binary(encrypted) -> true
        _ -> false
      end
  end

  def service_account_json do
    cond do
      present?(System.get_env("FIREBASE_SERVICE_ACCOUNT_JSON")) ->
        System.get_env("FIREBASE_SERVICE_ACCOUNT_JSON")

      true ->
        case get_firebase_setting() do
          %FirebaseSetting{service_account_encrypted: encrypted} when is_binary(encrypted) ->
            case Crypto.decrypt(encrypted) do
              {:ok, json} -> json
              _ -> nil
            end

          _ ->
            nil
        end
    end
  end

  def update_firebase_setting(attrs) do
    setting = firebase_setting()
    attrs = Map.new(attrs, fn {key, value} -> {to_string(key), value} end)
    service_account = Map.get(attrs, "service_account_json")
    attrs = Map.drop(attrs, ["service_account_json"])

    with {:ok, service_account_encrypted} <-
           encrypt_service_account_if_present(service_account, setting),
         {:ok, updated} <-
           setting
           |> FirebaseSetting.changeset(attrs)
           |> maybe_put_encrypted_service_account(service_account_encrypted)
           |> Repo.insert_or_update() do
      {:ok, updated}
    end
  end

  defp maybe_put_encrypted_service_account(changeset, nil), do: changeset

  defp maybe_put_encrypted_service_account(changeset, encrypted) do
    Ecto.Changeset.put_change(changeset, :service_account_encrypted, encrypted)
  end

  defp encrypt_service_account_if_present(nil, _setting), do: {:ok, nil}
  defp encrypt_service_account_if_present("", _setting), do: {:ok, nil}

  defp encrypt_service_account_if_present(json, _setting) when is_binary(json) do
    case Jason.decode(json) do
      {:ok, %{"type" => "service_account", "project_id" => _project_id, "private_key" => _key}} ->
        case Crypto.encrypt(json) do
          encrypted when is_binary(encrypted) -> {:ok, encrypted}
          {:error, reason} -> {:error, reason}
        end

      {:ok, _} ->
        {:error, :invalid_service_account_json}

      {:error, _} ->
        {:error, :invalid_service_account_json}
    end
  end

  defp present?(value), do: is_binary(value) and String.trim(value) != ""

  ## Sandbox / production provider credentials ------------------------------

  @key_context "virtual-stage/integration-keys"

  @ai_vendors [
    %{
      id: "openai",
      name: "OpenAI",
      base_url: "https://api.openai.com/v1",
      model: "gpt-4o-mini"
    },
    %{
      id: "google_gemini",
      name: "Google Gemini",
      base_url: "https://generativelanguage.googleapis.com/v1beta/openai",
      model: "gemini-2.0-flash"
    },
    %{
      id: "anthropic",
      name: "Anthropic Claude",
      base_url: "https://api.anthropic.com/v1",
      model: "claude-3-5-sonnet-latest"
    },
    %{
      id: "groq",
      name: "Groq",
      base_url: "https://api.groq.com/openai/v1",
      model: "llama-3.3-70b-versatile"
    },
    %{
      id: "mistral",
      name: "Mistral",
      base_url: "https://api.mistral.ai/v1",
      model: "mistral-small-latest"
    },
    %{
      id: "together",
      name: "Together AI",
      base_url: "https://api.together.xyz/v1",
      model: "meta-llama/Llama-3.3-70B-Instruct-Turbo"
    },
    %{
      id: "openrouter",
      name: "OpenRouter",
      base_url: "https://openrouter.ai/api/v1",
      model: "openai/gpt-4o-mini"
    },
    %{
      id: "ollama",
      name: "Ollama (local)",
      base_url: "http://localhost:11434/v1",
      model: "llama3.2"
    },
    %{
      id: "custom",
      name: "Custom OpenAI-compatible",
      base_url: "",
      model: ""
    }
  ]

  def ai_vendors, do: @ai_vendors

  def ai_vendor(id) do
    Enum.find(@ai_vendors, &(&1.id == id)) || Enum.find(@ai_vendors, &(&1.id == "openai"))
  end

  def ai_vendor_defaults(id) do
    vendor = ai_vendor(id)
    %{base_url: vendor.base_url, model: vendor.model}
  end

  @supported_providers [:google_maps, :ai, :payments]

  def supported_providers, do: @supported_providers

  def get_integration_setting(provider) do
    Repo.one(
      from s in IntegrationSetting,
        where: s.provider == ^to_string(provider),
        limit: 1
    )
  rescue
    _ -> nil
  end

  def integration_setting(provider) do
    get_integration_setting(provider) ||
      %IntegrationSetting{provider: to_string(provider), active_environment: "sandbox"}
  end

  @doc """
  Saves both environment keys (encrypted) and the optional AI endpoint/model.
  Blank key fields keep the existing saved key.
  """
  def update_integration_setting(provider, attrs) do
    setting = integration_setting(provider)
    attrs = Map.new(attrs, fn {key, value} -> {to_string(key), value} end)

    changeset =
      setting
      |> IntegrationSetting.changeset(attrs)
      |> Ecto.Changeset.put_change(:provider, to_string(provider))

    with {:ok, changeset} <-
           encrypt_many(changeset, [
             {:sandbox_key_encrypted, attrs["sandbox_key"]},
             {:production_key_encrypted, attrs["production_key"]},
             {:sandbox_secret_encrypted, attrs["sandbox_secret"]},
             {:production_secret_encrypted, attrs["production_secret"]},
             {:sandbox_passkey_encrypted, attrs["sandbox_passkey"]},
             {:production_passkey_encrypted, attrs["production_passkey"]}
           ]) do
      Repo.insert_or_update(changeset)
    end
  end

  defp encrypt_many(changeset, pairs) do
    Enum.reduce_while(pairs, {:ok, changeset}, fn {field, value}, {:ok, changeset} ->
      case put_encrypted_key(changeset, field, value) do
        {:ok, changeset} -> {:cont, {:ok, changeset}}
        error -> {:halt, error}
      end
    end)
  end

  @doc "Activates sandbox or production for one provider."
  def activate_environment(provider, environment) when environment in ["sandbox", "production"] do
    provider
    |> integration_setting()
    |> IntegrationSetting.changeset(%{active_environment: environment})
    |> Repo.insert_or_update()
  end

  @doc "Which environment is active for a provider (:sandbox | :production)."
  # AI providers do not have a sandbox mode; they always use the production key.
  def active_environment(:ai), do: :production

  def active_environment(provider) do
    case integration_setting(provider).active_environment do
      "production" -> :production
      _ -> :sandbox
    end
  end

  @doc "Configured status for each environment without exposing any secret."
  def key_status(provider) do
    setting = integration_setting(provider)

    %{
      sandbox: present?(setting.sandbox_key_encrypted) or env_key(provider) not in [nil, ""],
      production:
        present?(setting.production_key_encrypted) or env_key(provider) not in [nil, ""],
      active: active_environment(provider)
    }
  end

  @doc """
  Decrypted credentials for the active environment. Falls back to environment
  config (deploy secrets) when the database has no key for the active env.
  """
  def integration_credentials(provider) do
    setting = integration_setting(provider)
    environment = active_environment(provider)

    {encrypted, base_url, model, vendor} =
      case environment do
        :production ->
          {setting.production_key_encrypted, setting.production_base_url,
           setting.production_model, setting.production_vendor}

        :sandbox ->
          {setting.sandbox_key_encrypted, setting.sandbox_base_url, setting.sandbox_model,
           setting.sandbox_vendor}
      end

    vendor =
      if provider == :ai do
        vendor = blank_to_nil(vendor) || "openai"
        if Enum.any?(@ai_vendors, &(&1.id == vendor)), do: vendor, else: "custom"
      end

    defaults =
      if provider == :ai, do: ai_vendor_defaults(vendor), else: %{base_url: nil, model: nil}

    %{
      environment: environment,
      vendor: vendor,
      key: decrypt_or_nil(encrypted) || env_key(provider),
      base_url: blank_to_nil(base_url) || defaults.base_url || default_base_url(provider),
      model: blank_to_nil(model) || defaults.model
    }
  rescue
    _ ->
      %{
        environment: :sandbox,
        vendor: if(provider == :ai, do: "openai"),
        key: env_key(provider),
        base_url: default_base_url(provider),
        model: nil
      }
  end

  @doc "Active Daraja/M-Pesa configuration, with deploy env as fallback."
  def payment_config do
    setting = integration_setting(:payments)
    environment = active_environment(:payments)

    {key, secret, passkey, shortcode, party_b, transaction_type, callback_url, base_url} =
      case environment do
        :production ->
          {setting.production_key_encrypted, setting.production_secret_encrypted,
           setting.production_passkey_encrypted, setting.production_shortcode,
           setting.production_party_b, setting.production_transaction_type,
           setting.production_callback_url, setting.production_base_url}

        :sandbox ->
          {setting.sandbox_key_encrypted, setting.sandbox_secret_encrypted,
           setting.sandbox_passkey_encrypted, setting.sandbox_shortcode, setting.sandbox_party_b,
           setting.sandbox_transaction_type, setting.sandbox_callback_url,
           setting.sandbox_base_url}
      end

    env = Application.get_env(:virtual_stage, :daraja, [])
    shortcode = blank_to_nil(shortcode) || env[:shortcode]

    %{
      environment: environment,
      consumer_key: decrypt_or_nil(key) || env[:consumer_key],
      consumer_secret: decrypt_or_nil(secret) || env[:consumer_secret],
      passkey: decrypt_or_nil(passkey) || env[:passkey],
      shortcode: shortcode,
      # Buy Goods uses the Till as PartyB while BusinessShortCode stays the store
      # shortcode. PayBill can keep PartyB == shortcode.
      party_b: blank_to_nil(party_b) || env[:party_b] || shortcode,
      transaction_type:
        blank_to_nil(transaction_type) || env[:transaction_type] || "CustomerPayBillOnline",
      callback_url: blank_to_nil(callback_url) || env[:callback_url],
      base_url: blank_to_nil(base_url) || env[:base_url] || payment_base_url(environment)
    }
  rescue
    _ -> %{}
  end

  @doc "True while payments run against the Safaricom sandbox (charges KES 1)."
  def payment_sandbox?, do: active_environment(:payments) == :sandbox

  def payment_key_status do
    setting = integration_setting(:payments)

    sandbox_ready? =
      present?(setting.sandbox_key_encrypted) and present?(setting.sandbox_secret_encrypted) and
        present?(setting.sandbox_passkey_encrypted) and present?(setting.sandbox_shortcode) and
        present?(setting.sandbox_callback_url)

    production_ready? =
      present?(setting.production_key_encrypted) and
        present?(setting.production_secret_encrypted) and
        present?(setting.production_passkey_encrypted) and present?(setting.production_shortcode) and
        present?(setting.production_callback_url)

    %{
      sandbox: sandbox_ready?,
      production: production_ready?,
      active: active_environment(:payments)
    }
  rescue
    _ -> %{sandbox: false, production: false, active: :sandbox}
  end

  def payment_configured? do
    config = payment_config()

    Enum.all?(
      [:consumer_key, :consumer_secret, :passkey, :shortcode, :callback_url, :base_url],
      &present?(config[&1])
    )
  end

  def google_maps_api_key, do: integration_credentials(:google_maps).key

  @doc "Merged AI config: database active environment first, deploy env as fallback."
  def ai_config do
    base = Application.get_env(:virtual_stage, :ai, []) |> Enum.into(%{})
    credentials = integration_credentials(:ai)

    base
    |> Map.put(:api_key, credentials.key || base[:api_key])
    |> Map.put(:base_url, credentials.base_url || base[:base_url])
    |> Map.put(:model, credentials.model || base[:model])
    |> Map.put(:vendor, credentials.vendor || base[:vendor] || "openai")
  end

  defp put_encrypted_key(changeset, _field, value) when value in [nil, ""], do: {:ok, changeset}

  defp put_encrypted_key(changeset, field, value) when is_binary(value) do
    case Crypto.encrypt(String.trim(value), @key_context) do
      encrypted when is_binary(encrypted) ->
        {:ok, Ecto.Changeset.put_change(changeset, field, encrypted)}

      _ ->
        {:error, :encryption_failed}
    end
  end

  defp decrypt_or_nil(nil), do: nil

  defp decrypt_or_nil(encrypted) do
    case Crypto.decrypt(encrypted, @key_context) do
      {:ok, value} -> blank_to_nil(value)
      _ -> nil
    end
  end

  defp env_key(:google_maps) do
    System.get_env("GOOGLE_MAPS_API_KEY") ||
      get_in(Application.get_env(:virtual_stage, :google_maps, []), [:api_key])
  end

  defp env_key(:ai), do: get_in(Application.get_env(:virtual_stage, :ai, []), [:api_key])
  defp env_key(_provider), do: nil

  defp default_base_url(:ai) do
    get_in(Application.get_env(:virtual_stage, :ai, []), [:base_url]) ||
      "https://api.openai.com/v1"
  end

  defp default_base_url(_provider), do: nil

  defp payment_base_url(:production), do: "https://api.safaricom.co.ke"
  defp payment_base_url(_environment), do: "https://sandbox.safaricom.co.ke"

  defp blank_to_nil(value) when is_binary(value) do
    if String.trim(value) == "", do: nil, else: String.trim(value)
  end

  defp blank_to_nil(_value), do: nil
end
