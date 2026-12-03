Postgrex.Types.define(
  VirtualStage.PostgresTypes,
  [Geo.PostGIS.Extension] ++ Ecto.Adapters.Postgres.extensions(),
  json: Jason
)

defmodule VirtualStage.PostgresTypes.Info do
  @moduledoc """
  Documentation anchor for the generated `VirtualStage.PostgresTypes` module.

  `Postgrex.Types.define/3` generates the module at compile time; keeping the
  call in a dedicated file makes the PostGIS dependency obvious in the codebase.
  """
end
