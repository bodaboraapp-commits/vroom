defmodule VirtualStage.Crypto do
  @moduledoc """
  Authenticated encryption for integration secrets stored in the database.
  Uses the endpoint `secret_key_base` so secrets are never stored in plaintext.
  """

  @context "virtual-stage/firebase-service-account"

  def encrypt(plaintext, context \\ @context)

  def encrypt(plaintext, context) when is_binary(plaintext) do
    case secret_key_base() do
      secret when is_binary(secret) and secret != "" ->
        Plug.Crypto.encrypt(secret, context, plaintext)

      _ ->
        {:error, :missing_secret_key_base}
    end
  end

  def decrypt(ciphertext, context \\ @context)

  def decrypt(ciphertext, context) when is_binary(ciphertext) do
    case secret_key_base() do
      secret when is_binary(secret) and secret != "" ->
        case Plug.Crypto.decrypt(secret, context, ciphertext) do
          {:ok, value} -> {:ok, value}
          {:error, _reason} -> {:error, :invalid_ciphertext}
        end

      _ ->
        {:error, :missing_secret_key_base}
    end
  end

  def decrypt(nil, _context), do: {:error, :not_configured}

  defp secret_key_base do
    Application.get_env(:virtual_stage, VirtualStageWeb.Endpoint, [])[:secret_key_base] ||
      Application.get_env(:virtual_stage, :secret_key_base)
  end
end
