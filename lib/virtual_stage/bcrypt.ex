defmodule Bcrypt do
  @moduledoc """
  Drop-in replacement for the small `bcrypt_elixir` API surface this app uses.

  The managed build environment has no C toolchain, so bcrypt's NIF cannot be
  compiled. One-time login codes are instead hashed with
  PBKDF2-HMAC-SHA256 (100_000 rounds, 16-byte random salt), which gives the
  same `hash_pwd_salt/1` + `verify_pass/2` contract the accounts context calls.

  The stored format is self-describing and versioned so it can be migrated to
  real bcrypt later:

      pbkdf2-sha256$<iterations>$<salt>$<digest>

  On a machine with a compiler, remove this module and re-add
  `{:bcrypt_elixir, "~> 3.3"}` to `mix.exs`; the call sites stay unchanged.
  """

  @format "pbkdf2-sha256"
  @iterations 100_000
  @salt_bytes 16
  @key_bytes 32

  @doc """
  Hashes a password / one-time code with a fresh random salt.
  """
  def hash_pwd_salt(password) when is_binary(password) do
    salt = :crypto.strong_rand_bytes(@salt_bytes)
    digest = pbkdf2(password, salt, @iterations, @key_bytes)

    Enum.join(
      [
        @format,
        Integer.to_string(@iterations),
        Base.url_encode64(salt, padding: false),
        Base.url_encode64(digest, padding: false)
      ],
      "$"
    )
  end

  @doc """
  Verifies a plaintext password against a stored hash.

  Returns `true`/`false` and never raises on malformed input, matching
  `bcrypt_elixir`'s behaviour.
  """
  def verify_pass(password, hash) when is_binary(password) and is_binary(hash) do
    case String.split(hash, "$") do
      [@format, iterations, salt, digest] ->
        with {iterations, ""} <- Integer.parse(iterations),
             true <- iterations in 1_000..1_000_000,
             {:ok, salt} <- Base.url_decode64(salt, padding: false),
             {:ok, expected} <- Base.url_decode64(digest, padding: false),
             true <- byte_size(expected) > 0 do
          candidate = pbkdf2(password, salt, iterations, byte_size(expected))
          Plug.Crypto.secure_compare(candidate, expected)
        else
          _ -> false
        end

      _ ->
        false
    end
  end

  def verify_pass(_password, _hash), do: false

  defp pbkdf2(password, salt, iterations, key_bytes) do
    :crypto.pbkdf2_hmac(:sha256, password, salt, iterations, key_bytes)
  end
end
