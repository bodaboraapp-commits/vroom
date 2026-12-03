defmodule VirtualStage.Repo do
  use Ecto.Repo,
    otp_app: :virtual_stage,
    adapter: Ecto.Adapters.Postgres
end
