defmodule VirtualStage.Firebase do
  @moduledoc """
  Production rider login with Firebase Authentication.

  The browser uses the Firebase Web SDK for phone verification and obtains an
  ID token. The Phoenix server verifies that token locally against Firebase's
  rotating RSA public keys (the same checks the Firebase Admin SDK performs):
  algorithm, signature, issuer, audience, expiry, subject and phone provider.

  Only the phone number from the verified token is trusted; the browser is never
  allowed to choose the account.
  """

  require Logger

  alias VirtualStage.Accounts
  alias VirtualStage.Integrations

  @jwks_url "https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com"
  @clock_skew_seconds 300
  @jwks_cache_seconds 3_600

  def login_enabled? do
    Application.get_env(:virtual_stage, :firebase_login_override) in ["1", "true", "yes"] ||
      (is_nil(Application.get_env(:virtual_stage, :firebase_login_override)) and
         production_environment?() and not is_nil(client_config()))
  end

  def client_config, do: Integrations.public_firebase_config()

  def verify_id_token(token) when is_binary(token) do
    with [header_segment, claims_segment, signature_segment] <- String.split(token, "."),
         {:ok, header} <- decode_segment(header_segment),
         {:ok, claims} <- decode_segment(claims_segment),
         true <- header["alg"] == "RS256",
         {:ok, key} <- signing_key(header["kid"]),
         {:ok, signature} <- base64url_decode(signature_segment),
         true <- verify_signature(header_segment <> "." <> claims_segment, signature, key),
         :ok <- validate_claims(claims),
         {:ok, phone} <- verified_phone(claims) do
      {:ok, %{uid: claims["sub"], phone_number: phone}}
    else
      reason ->
        Logger.warning("[Firebase] token verification failed: #{inspect(reason)}")
        {:error, :invalid_token}
    end
  end

  def verify_id_token(_token), do: {:error, :invalid_token}

  @doc "Login helper used by the LiveView after a verified Firebase token."
  def user_for_verified_token(%{phone_number: phone}) do
    Accounts.get_or_create_user(phone)
  end

  defp production_environment? do
    Application.get_env(:virtual_stage, :environment) == :prod
  end

  defp validate_claims(claims) do
    project_id = project_id()
    now = System.system_time(:second)

    cond do
      is_nil(project_id) ->
        {:error, :not_configured}

      claims["aud"] != project_id ->
        {:error, :wrong_audience}

      claims["iss"] != "https://securetoken.google.com/#{project_id}" ->
        {:error, :wrong_issuer}

      not is_integer(claims["exp"]) or claims["exp"] <= now ->
        {:error, :expired}

      not is_integer(claims["iat"]) or claims["iat"] > now + @clock_skew_seconds ->
        {:error, :issued_in_future}

      not is_binary(claims["sub"]) or claims["sub"] == "" ->
        {:error, :missing_subject}

      get_in(claims, ["firebase", "sign_in_provider"]) != "phone" ->
        {:error, :not_phone_auth}

      true ->
        :ok
    end
  end

  defp verified_phone(%{"phone_number" => phone}) when is_binary(phone) do
    normalized = Accounts.normalize_phone(phone)

    if Accounts.valid_phone?(normalized),
      do: {:ok, normalized},
      else: {:error, :invalid_phone}
  end

  defp verified_phone(_claims), do: {:error, :missing_phone}

  defp project_id do
    case Integrations.get_firebase_setting() do
      %{project_id: project_id} when is_binary(project_id) and project_id != "" ->
        project_id

      _ ->
        service_account_project_id()
    end
  end

  defp service_account_project_id do
    with json when is_binary(json) <- Integrations.service_account_json(),
         {:ok, %{"project_id" => project_id}} when is_binary(project_id) <- Jason.decode(json) do
      project_id
    else
      _ -> nil
    end
  end

  defp signing_key(kid) when is_binary(kid) do
    jwks()
    |> Enum.find(fn key -> key["kid"] == kid end)
    |> case do
      nil -> {:error, :unknown_key}
      jwk -> rsa_public_key(jwk)
    end
  end

  defp signing_key(_kid), do: {:error, :missing_key_id}

  defp rsa_public_key(%{"kty" => "RSA", "n" => n, "e" => e}) do
    with {:ok, modulus} <- base64url_decode(n),
         {:ok, exponent} <- base64url_decode(e) do
      {:ok, {:RSAPublicKey, :binary.decode_unsigned(modulus), :binary.decode_unsigned(exponent)}}
    end
  end

  defp rsa_public_key(_jwk), do: {:error, :unsupported_key}

  defp verify_signature(signing_input, signature, key) do
    :public_key.verify(signing_input, :sha256, signature, key)
  rescue
    _ -> false
  end

  defp jwks do
    cache_key = {__MODULE__, :jwks}
    now = System.system_time(:second)

    case :persistent_term.get(cache_key, nil) do
      %{fetched_at: fetched_at, keys: keys} when now - fetched_at < @jwks_cache_seconds ->
        keys

      _ ->
        keys = fetch_jwks()
        if keys != [], do: :persistent_term.put(cache_key, %{fetched_at: now, keys: keys})
        keys
    end
  end

  defp fetch_jwks do
    case fetch_remote_jwks() do
      [] -> fallback_jwks()
      keys -> keys
    end
  end

  defp fetch_remote_jwks do
    case Req.get(@jwks_url,
           receive_timeout: 5_000,
           connect_options: [transport_opts: [cacertfile: ca_bundle()]]
         ) do
      {:ok, %Req.Response{status: 200, body: body}} ->
        decoded = if is_binary(body), do: Jason.decode(body), else: {:ok, body}

        with {:ok, %{"keys" => keys}} when is_list(keys) <- decoded do
          keys
        else
          _ -> []
        end

      _ ->
        []
    end
  end

  # The managed Windows build sandbox cannot reach Google's DNS helper. Deployments
  # with normal networking always use the fresh remote JWKS; this bundled copy is
  # a last-resort so token checks still work offline.
  defp fallback_jwks do
    path = Application.app_dir(:virtual_stage, "priv/firebase_jwks.json")

    with {:ok, body} <- File.read(path),
         {:ok, %{"keys" => keys}} when is_list(keys) <- Jason.decode(body) do
      keys
    else
      _ -> []
    end
  end

  defp ca_bundle do
    [
      System.get_env("CA_BUNDLE_PATH"),
      System.get_env("SSL_CERT_FILE"),
      Path.expand(".runtime/git/ucrt64/etc/ssl/certs/ca-bundle.crt"),
      "/etc/ssl/certs/ca-certificates.crt",
      "/etc/pki/tls/certs/ca-bundle.crt",
      "/usr/local/etc/openssl/cert.pem"
    ]
    |> Enum.find(fn path -> is_binary(path) and path != "" and File.exists?(path) end)
  end

  defp decode_segment(segment) do
    with {:ok, decoded} <- base64url_decode(segment),
         {:ok, json} <- Jason.decode(decoded) do
      {:ok, json}
    end
  end

  defp base64url_decode(value) when is_binary(value) do
    value = String.replace(value, "-", "+") |> String.replace("_", "/")
    padding = String.duplicate("=", rem(4 - rem(byte_size(value), 4), 4))
    Base.decode64(value <> padding)
  end
end
