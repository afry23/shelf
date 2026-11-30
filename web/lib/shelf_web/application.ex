defmodule ShelfWeb.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    settings = ShelfWeb.Settings.all()

    children = [
      ShelfWebWeb.Telemetry,
      {DNSCluster, query: Application.get_env(:shelf_web, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: ShelfWeb.PubSub},
      {DynamicSupervisor, name: ShelfWeb.Jobs.Supervisor, strategy: :one_for_one},
      {ShelfWeb.Jobs.Manager, history: settings.jobs.history},
      {ShelfWeb.Rpc,
       binary: settings.shelf.binary,
       library: settings.shelf.library,
       pool_size: settings.rpc.pool_size,
       timeout_ms: settings.rpc.timeout_ms},
      ShelfWebWeb.Endpoint
    ]

    opts = [strategy: :one_for_one, name: ShelfWeb.Supervisor]
    Supervisor.start_link(children, opts)
  end

  @impl true
  def config_change(changed, _new, removed) do
    ShelfWebWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
