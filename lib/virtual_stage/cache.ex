defmodule VirtualStage.Cache do
  @moduledoc """
  Tiny process-local TTL cache for public, read-mostly data. Values are kept in
  :persistent_term so repeated page renders do not hit the database for the same
  CMS copy, platform settings or provider metadata on every request.
  """

  def fetch(key, ttl_ms, fun) do
    if Application.get_env(:virtual_stage, :environment) == :test do
      fun.()
    else
      fetch_cached(key, ttl_ms, fun)
    end
  end

  defp fetch_cached(key, ttl_ms, fun) do
    now = System.monotonic_time(:millisecond)

    case :persistent_term.get(key, nil) do
      %{expires_at: expires_at, value: value} when expires_at > now ->
        value

      _ ->
        value = fun.()
        :persistent_term.put(key, %{expires_at: now + ttl_ms, value: value})
        value
    end
  end

  def invalidate(key), do: :persistent_term.erase(key)
end
