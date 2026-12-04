defmodule VirtualStage.Integrations do
  @moduledoc """
  Integration configuration that admins can manage safely from the console.
  """

  import Ecto.Query, warn: false

  alias VirtualStage.Crypto
  alias VirtualStage.Integrations.FirebaseSetting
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
end
