defmodule VirtualStage.Services.Push do
  @moduledoc """
  Web Push behaviour. The live implementation encrypts the payload per RFC 8291
  and signs the request with VAPID; the log implementation is used in dev/tests.
  """

  @callback notify(user :: VirtualStage.Accounts.User.t(), payload :: map()) ::
              :ok | {:error, term()}

  def notify(user, payload) do
    VirtualStage.Services.impl(:push).notify(user, payload)
  end

  def public_key do
    VirtualStage.Push.Vapid.public_key()
  end
end

defmodule VirtualStage.Services.Push.Log do
  @moduledoc false
  @behaviour VirtualStage.Services.Push

  require Logger

  @impl true
  def notify(user, payload) do
    Logger.info("[PUSH] user=#{user.id} payload=#{inspect(payload)}")
    :ok
  end
end

defmodule VirtualStage.Services.Push.WebPush do
  @moduledoc """
  Encrypts and delivers a Web Push message using the subscription stored on the
  user record. Expired endpoints (404/410) return `{:error, :expired_subscription}`.
  """

  @behaviour VirtualStage.Services.Push

  require Logger

  alias VirtualStage.Push.Vapid

  @record_size 4096

  @impl true
  def notify(user, payload) do
    case user.push_subscription do
      %{"endpoint" => endpoint, "keys" => %{"p256dh" => p256dh, "auth" => auth}}
      when is_binary(endpoint) ->
        body = payload |> Jason.encode!() |> encrypt(p256dh, auth)

        case Req.post(endpoint,
               body: body,
               headers: [
                 {"Content-Type", "application/octet-stream"},
                 {"Content-Encoding", "aes128gcm"},
                 {"TTL", "86400"},
                 {"Authorization", Vapid.authorization(endpoint)}
               ],
               receive_timeout: 10_000,
               retry: false
             ) do
          {:ok, %{status: status}} when status in 200..299 ->
            :ok

          {:ok, %{status: status}} when status in [404, 410] ->
            {:error, :expired_subscription}

          {:ok, %{status: status}} ->
            Logger.warning("[PUSH] endpoint rejected message with #{status}")
            {:error, {:push_failed, status}}

          {:error, reason} ->
            {:error, reason}
        end

      _ ->
        {:error, :no_subscription}
    end
  end

  @doc """
  Encrypts a push payload for a subscription (RFC 8291, aes128gcm).
  """
  def encrypt(payload, p256dh, auth) do
    client_public = Base.url_decode64!(p256dh, padding: false)
    auth_secret = Base.url_decode64!(auth, padding: false)

    {server_public, server_private} = :crypto.generate_key(:ecdh, :secp256r1)
    shared_secret = :crypto.compute_key(:ecdh, client_public, server_private, :secp256r1)

    ikm =
      hkdf(
        auth_secret,
        shared_secret,
        "WebPush: info" <> <<0>> <> client_public <> server_public,
        32
      )

    salt = :crypto.strong_rand_bytes(16)
    prk = :crypto.mac(:hmac, :sha256, salt, ikm)

    content_key =
      :crypto.mac(:hmac, :sha256, prk, "Content-Encoding: aes128gcm" <> <<0, 1>>)
      |> binary_part(0, 16)

    nonce =
      :crypto.mac(:hmac, :sha256, prk, "Content-Encoding: nonce" <> <<0, 1>>)
      |> binary_part(0, 12)

    plaintext = payload <> <<2>>

    {ciphertext, tag} =
      :crypto.crypto_one_time_aead(:aes_128_gcm, content_key, nonce, plaintext, "", 16, true)

    salt <>
      <<@record_size::32>> <>
      <<byte_size(server_public)::8>> <>
      server_public <> ciphertext <> tag
  end

  defp hkdf(salt, ikm, info, length) do
    prk = :crypto.mac(:hmac, :sha256, salt, ikm)
    output = :crypto.mac(:hmac, :sha256, prk, info <> <<1>>)
    binary_part(output, 0, length)
  end
end
