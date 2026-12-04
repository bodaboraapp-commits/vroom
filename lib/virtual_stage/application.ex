defmodule VirtualStage.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    bootstrap_daraja_dns()

    children = [
      VirtualStageWeb.Telemetry,
      VirtualStage.Repo,
      {DNSCluster, query: Application.get_env(:virtual_stage, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: VirtualStage.PubSub},
      {Oban, Application.fetch_env!(:virtual_stage, Oban)},
      # Start to serve requests, typically the last entry
      VirtualStageWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: VirtualStage.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # The managed Windows runtime blocks Erlang's DNS helper, which is needed
  # before Req can reach Safaricom. A dev-only host override keeps local STK
  # checkout testable without changing production DNS behaviour.
  defp bootstrap_daraja_dns do
    with ip when is_binary(ip) <- System.get_env("DARAJA_HOST_IP"),
         [a, b, c, d] <- ip |> String.split(".") |> Enum.map(&String.to_integer/1) do
      :inet_db.set_lookup([:file, :dns])
      :inet_db.add_host({a, b, c, d}, [~c"sandbox.safaricom.co.ke"])
    else
      _ -> :ok
    end
  rescue
    _ -> :ok
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    VirtualStageWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
