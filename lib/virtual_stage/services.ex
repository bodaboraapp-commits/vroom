defmodule VirtualStage.Services do
  @moduledoc """
  Resolves the configured implementation for each third party integration.

  Every provider sits behind a behaviour with two implementations: the live HTTP
  client and a deterministic local simulator. `config :virtual_stage, :services`
  selects which one runs, so development and tests never need external
  credentials while production uses the real APIs.
  """

  def impl(key) do
    :virtual_stage
    |> Application.get_env(:services, [])
    |> Keyword.fetch!(key)
  end
end
