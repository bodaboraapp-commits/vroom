defmodule VirtualStage.Release do
  @moduledoc """
  Tasks run inside a release (no Mix available).

  Used by the container entrypoint:

      bin/migrate      # run all pending Ecto migrations
      bin/seed         # seed demo data (only when SEED_DEMO=1)
  """
  @app :virtual_stage

  def migrate do
    load_app()

    for repo <- repos() do
      {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :up, all: true))
    end

    :ok
  end

  def rollback(repo, version) do
    load_app()
    {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :down, to: version))
  end

  def seed do
    load_app()

    for repo <- repos() do
      {:ok, _, _} =
        Ecto.Migrator.with_repo(repo, fn _repo ->
          Code.eval_file("priv/repo/seeds.exs")
        end)
    end

    :ok
  end

  defp repos, do: Application.fetch_env!(@app, :ecto_repos)

  defp load_app do
    Application.load(@app)
  end
end
