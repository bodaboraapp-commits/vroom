defmodule VirtualStage.Integrations.Health do
  @moduledoc """
  Live integration checks for the admin console.

  Each check makes a small, read-only request (or validates a key locally where
  the provider has no safe ping endpoint) and returns a structured result for
  the UI. Secrets are never included in the result.
  """

  alias VirtualStage.Integrations

  @timeout 6_000

  @type result :: %{status: :working | :not_working | :unverified, message: String.t()}

  def test(provider, attrs \\ %{})

  def test(provider, attrs)
      when provider in [:ai, :google_maps, :sms, :payments, :kyc, :push, :firebase] do
    started = System.monotonic_time(:millisecond)

    result =
      try do
        do_test(provider, attrs)
      rescue
        _ -> not_working("The integration check failed unexpectedly.")
      catch
        _, _ -> not_working("The integration check timed out.")
      end

    Map.put(result, :latency_ms, System.monotonic_time(:millisecond) - started)
  end

  def test(_provider, _attrs), do: not_working("Unknown integration.")

  defp do_test(:ai, attrs) do
    credentials = Integrations.integration_credentials(:ai)
    key = attr(attrs, "production_key") || credentials.key
    base_url = attr(attrs, "production_base_url") || credentials.base_url
    model = attr(attrs, "production_model") || credentials.model

    cond do
      blank?(key) -> not_working("No AI API key saved.")
      blank?(base_url) -> not_working("No AI base URL configured.")
      true -> check_ai_endpoint(base_url, key, model)
    end
  end

  defp do_test(:google_maps, attrs) do
    environment = Integrations.active_environment(:google_maps)
    prefix = Atom.to_string(environment)
    credentials = Integrations.integration_credentials(:google_maps)
    key = attr(attrs, "#{prefix}_key") || credentials.key

    if blank?(key) do
      not_working("No Google Maps API key saved for the active environment.")
    else
      url =
        "https://maps.googleapis.com/maps/api/geocode/json?address=" <>
          URI.encode_www_form("Nairobi CBD") <> "&key=" <> URI.encode_www_form(key)

      case request_get(url) do
        {:ok, %Req.Response{status: 200, body: body}} ->
          case decode(body) do
            %{"status" => "OK"} ->
              working("Google Maps responded successfully.")

            %{"status" => "ZERO_RESULTS"} ->
              working("Google Maps key is valid.")

            %{"status" => status, "error_message" => message} when is_binary(message) ->
              not_working("Google Maps returned #{status}: #{String.slice(message, 0, 180)}")

            %{"status" => status} ->
              not_working("Google Maps returned #{status}.")

            _ ->
              not_working("Google Maps returned an unexpected response.")
          end

        {:ok, %Req.Response{status: 401}} ->
          not_working("Google Maps rejected the API key.")

        {:ok, %Req.Response{status: 403}} ->
          not_working("Google Maps denied the request. Check API restrictions and billing.")

        {:ok, %Req.Response{status: status}} ->
          not_working("Google Maps returned HTTP #{status}.")

        {:error, _reason} ->
          not_working("Could not reach Google Maps.")
      end
    end
  end

  defp do_test(:sms, _attrs) do
    config = Application.get_env(:virtual_stage, :africas_talking, [])
    key = System.get_env("AFRICAS_TALKING_API_KEY") || Keyword.get(config, :api_key)
    username = System.get_env("AFRICAS_TALKING_USERNAME") || Keyword.get(config, :username)

    cond do
      blank?(key) or blank?(username) ->
        not_working("Africa's Talking API key or username is missing.")

      true ->
        url =
          "https://api.africastalking.com/version1/user?username=#{URI.encode_www_form(username)}"

        case request_get(url, headers: [{"apiKey", key}, {"Accept", "application/json"}]) do
          {:ok, %Req.Response{status: 200}} ->
            working("Africa's Talking accepted the credentials.")

          {:ok, %Req.Response{status: 401}} ->
            not_working("Africa's Talking rejected the API key.")

          {:ok, %Req.Response{status: 403}} ->
            not_working("Africa's Talking denied the request.")

          {:ok, %Req.Response{status: status}} ->
            not_working("Africa's Talking returned HTTP #{status}.")

          {:error, _} ->
            not_working("Could not reach Africa's Talking.")
        end
    end
  end

  defp do_test(:payments, _attrs) do
    config = Application.get_env(:virtual_stage, :daraja, [])
    key = System.get_env("DARAJA_CONSUMER_KEY") || Keyword.get(config, :consumer_key)
    secret = System.get_env("DARAJA_CONSUMER_SECRET") || Keyword.get(config, :consumer_secret)

    base =
      System.get_env("DARAJA_BASE_URL") || Keyword.get(config, :base_url) ||
        "https://sandbox.safaricom.co.ke"

    cond do
      blank?(key) or blank?(secret) ->
        not_working("Daraja consumer key or secret is missing.")

      true ->
        url =
          String.trim_trailing(base, "/") <> "/oauth/v1/generate?grant_type=client_credentials"

        auth = Base.encode64(key <> ":" <> secret)

        case request_post(url, headers: [{"authorization", "Basic " <> auth}]) do
          {:ok, %Req.Response{status: 200, body: body}} ->
            if is_binary(access_token(body)),
              do: working("Daraja OAuth token issued successfully."),
              else: not_working("Daraja did not return an access token.")

          {:ok, %Req.Response{status: 401}} ->
            not_working("Daraja rejected the credentials.")

          {:ok, %Req.Response{status: 403}} ->
            not_working("Daraja denied the request.")

          {:ok, %Req.Response{status: status}} ->
            not_working("Daraja returned HTTP #{status}.")

          {:error, _} ->
            not_working("Could not reach Daraja.")
        end
    end
  end

  defp do_test(:kyc, _attrs) do
    config = Application.get_env(:virtual_stage, :smile_id, [])
    key = System.get_env("SMILE_ID_API_KEY") || Keyword.get(config, :api_key)
    partner = System.get_env("SMILE_ID_PARTNER_ID") || Keyword.get(config, :partner_id)

    if blank?(key) or blank?(partner) do
      not_working("Smile ID API key or partner ID is missing.")
    else
      unverified("Credentials are present. Smile ID has no safe read-only ping endpoint.")
    end
  end

  defp do_test(:push, _attrs) do
    config = Application.get_env(:virtual_stage, :web_push, [])
    public = System.get_env("VAPID_PUBLIC_KEY") || Keyword.get(config, :public_key)
    private = System.get_env("VAPID_PRIVATE_KEY") || Keyword.get(config, :private_key)

    cond do
      blank?(public) or blank?(private) ->
        not_working("VAPID public or private key is missing.")

      not valid_base64url?(public) ->
        not_working("VAPID public key is not valid base64url.")

      true ->
        working("VAPID keys are present and valid.")
    end
  end

  defp do_test(:firebase, _attrs) do
    case Integrations.public_firebase_config() do
      nil ->
        not_working("Firebase web configuration is missing.")

      config ->
        url =
          "https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=" <>
            URI.encode_www_form(config.apiKey)

        case request_post(url, json: %{"idToken" => "integration-test-token"}) do
          {:ok, %Req.Response{status: status}} when status in 200..299 ->
            working("Firebase Identity Toolkit responded successfully.")

          {:ok, %Req.Response{body: body}} ->
            message = decode_message(body)

            if String.contains?(message, [
                 "API_KEY_INVALID",
                 "API key not valid",
                 "invalid API key"
               ]) do
              not_working("Firebase rejected the Web API key.")
            else
              working("Firebase Identity Toolkit is reachable and the API key is accepted.")
            end

          {:error, _} ->
            not_working("Could not reach Firebase Identity Toolkit.")
        end
    end
  end

  defp request_get(url, opts \\ []) do
    Req.get(url, Keyword.merge(request_options(), opts))
  end

  defp request_post(url, opts) do
    Req.post(url, Keyword.merge(request_options(), opts))
  end

  defp request_options do
    base = [receive_timeout: @timeout, retry: false]

    case ca_bundle() do
      nil -> base
      path -> base ++ [connect_options: [transport_opts: [cacertfile: path]]]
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

  defp check_ai_endpoint(base_url, key, model) do
    url = String.trim_trailing(base_url, "/") <> "/models"

    case request_get(url,
           headers: [{"authorization", "Bearer " <> key}, {"accept", "application/json"}]
         ) do
      {:ok, %Req.Response{status: 200, body: body}} ->
        check_ai_model(model, body)

      {:ok, %Req.Response{status: 401}} ->
        not_working("AI provider rejected the key.")

      {:ok, %Req.Response{status: 403}} ->
        not_working("AI provider denied access to the key.")

      {:ok, %Req.Response{status: 404}} ->
        check_ai_chat(base_url, key, model)

      {:ok, %Req.Response{status: status}} ->
        not_working("AI provider returned HTTP #{status}.")

      {:error, _} ->
        not_working("Could not reach the AI provider.")
    end
  end

  defp check_ai_model(model, body) do
    case decode(body) do
      %{"data" => rows} when is_list(rows) ->
        ids =
          for %{"id" => id} <- rows, is_binary(id), do: id

        cond do
          blank?(model) ->
            working("AI provider accepted the key. No model is selected.")

          ids == [] ->
            working("AI provider accepted the key.")

          model in ids ->
            working("AI provider accepted the key and model.")

          true ->
            not_working(
              "The key is valid, but model '#{model}' is not available from this provider."
            )
        end

      _ ->
        working("AI provider accepted the key.")
    end
  end

  defp check_ai_chat(base_url, key, model) do
    if blank?(model) do
      not_working("AI provider does not expose a model list and no model is configured.")
    else
      url = String.trim_trailing(base_url, "/") <> "/chat/completions"

      body = %{
        "model" => model,
        "messages" => [%{"role" => "user", "content" => "ping"}],
        "max_tokens" => 1
      }

      case request_post(url,
             json: body,
             headers: [{"authorization", "Bearer " <> key}, {"accept", "application/json"}]
           ) do
        {:ok, %Req.Response{status: 200}} ->
          working("AI provider completed a test request.")

        {:ok, %Req.Response{status: 401}} ->
          not_working("AI provider rejected the key.")

        {:ok, %Req.Response{status: 403}} ->
          not_working("AI provider denied access.")

        {:ok, %Req.Response{status: status}} ->
          not_working("AI provider returned HTTP #{status}.")

        {:error, _} ->
          not_working("Could not reach the AI provider.")
      end
    end
  end

  defp working(message), do: %{status: :working, message: message}
  defp not_working(message), do: %{status: :not_working, message: message}
  defp unverified(message), do: %{status: :unverified, message: message}

  defp attr(attrs, key) do
    value = attrs[key] || attrs[String.to_atom(key)]
    if blank?(value), do: nil, else: String.trim(value)
  end

  defp blank?(value), do: value in [nil, ""] or (is_binary(value) and String.trim(value) == "")

  defp decode(body) when is_map(body), do: body

  defp decode(body) when is_binary(body) do
    case Jason.decode(body) do
      {:ok, decoded} -> decoded
      _ -> %{}
    end
  end

  defp decode(_body), do: %{}

  defp decode_message(body) do
    case decode(body) do
      %{"error" => %{"message" => message}} when is_binary(message) -> message
      %{"error" => error} when is_binary(error) -> error
      _ -> ""
    end
  end

  defp access_token(body) do
    case decode(body) do
      %{"access_token" => token} when is_binary(token) -> token
      _ -> nil
    end
  end

  defp valid_base64url?(value) when is_binary(value) do
    value = String.replace(value, "-", "+") |> String.replace("_", "/")
    padding = String.duplicate("=", rem(4 - rem(byte_size(value), 4), 4))
    match?({:ok, _}, Base.decode64(value <> padding))
  end

  defp valid_base64url?(_value), do: false
end
