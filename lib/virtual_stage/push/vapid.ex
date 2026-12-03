defmodule VirtualStage.Push.Vapid do
  @moduledoc """
  VAPID (RFC 8292) key management and JWT signing for Web Push.

  Keys come from `config :virtual_stage, :web_push` in production. In development
  a key pair is generated on first use and memoised in `:persistent_term`, so the
  browser can subscribe without any manual setup.
  """

  @key {__MODULE__, :keys}

  @doc "Base64URL encoded uncompressed P-256 public key (safe to expose to the client)."
  def public_key do
    load_keys().public_key
  end

  @doc "Base64URL encoded VAPID Authorization header value for a push endpoint."
  def authorization(endpoint) do
    "vapid t=#{sign_jwt(endpoint)}, k=#{public_key()}"
  end

  defp load_keys do
    case :persistent_term.get(@key, nil) do
      nil ->
        keys = configured_keys() || generate_keys()
        :persistent_term.put(@key, keys)
        keys

      keys ->
        keys
    end
  end

  defp configured_keys do
    config = Application.get_env(:virtual_stage, :web_push, [])
    public = config[:public_key]
    private = config[:private_key]

    if public in [nil, ""] or private in [nil, ""] do
      nil
    else
      %{public_key: public, private_key: private}
    end
  end

  defp generate_keys do
    {public, private} = :crypto.generate_key(:ecdh, :secp256r1)

    %{
      public_key: Base.url_encode64(public, padding: false),
      private_key: Base.url_encode64(private, padding: false)
    }
  end

  @doc "Builds a signed VAPID JWT for the push service origin."
  def sign_jwt(endpoint) do
    %{private_key: private_key} = load_keys()
    config = Application.get_env(:virtual_stage, :web_push, [])
    audience = audience(endpoint)
    subject = config[:subject] || "mailto:ops@virtualstage.co.ke"
    now = System.system_time(:second)

    header = %{"typ" => "JWT", "alg" => "ES256"}
    claims = %{"aud" => audience, "exp" => now + 12 * 60 * 60, "sub" => subject}

    signing_input =
      b64url(Jason.encode!(header)) <> "." <> b64url(Jason.encode!(claims))

    der_signature =
      :crypto.sign(:ecdsa, :sha256, signing_input, [
        Base.url_decode64!(private_key, padding: false),
        :secp256r1
      ])

    signing_input <> "." <> b64url(der_to_raw(der_signature))
  end

  @doc "Converts an ASN.1 DER ECDSA signature to the raw r||s 64 byte form."
  def der_to_raw(<<0x30, rest::binary>>) do
    {_seq_len, rest} = der_length(rest)
    {r, rest} = der_integer(rest)
    {s, _rest} = der_integer(rest)
    pad(r) <> pad(s)
  end

  defp der_length(<<length, rest::binary>>) when length < 0x80, do: {length, rest}

  defp der_length(<<0x81, length, rest::binary>>), do: {length, rest}

  defp der_length(<<0x82, length::16, rest::binary>>), do: {length, rest}

  defp der_integer(<<0x02, length, rest::binary>>) do
    value = binary_part(rest, 0, length)
    tail = binary_part(rest, length, byte_size(rest) - length)
    {strip_leading_zeros(value), tail}
  end

  defp strip_leading_zeros(<<0, rest::binary>>) when byte_size(rest) > 0,
    do: strip_leading_zeros(rest)

  defp strip_leading_zeros(value), do: value

  defp pad(value) do
    value =
      if byte_size(value) > 32, do: binary_part(value, byte_size(value) - 32, 32), else: value

    :binary.copy(<<0>>, 32 - byte_size(value)) <> value
  end

  defp audience(endpoint) do
    uri = URI.parse(endpoint)
    "#{uri.scheme}://#{uri.host}"
  end

  defp b64url(value), do: Base.url_encode64(value, padding: false)
end
