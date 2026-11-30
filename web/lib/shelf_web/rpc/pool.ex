defmodule ShelfWeb.Rpc.Pool do
  @moduledoc false
  @behaviour NimblePool

  alias ShelfWeb.Rpc.Worker

  @doc "The timeout a pool was started with."
  def timeout(name) do
    :persistent_term.get({__MODULE__, name}, 30_000)
  end

  @impl NimblePool
  def init_pool(opts) do
    :persistent_term.put({__MODULE__, opts[:name]}, Keyword.get(opts, :timeout_ms, 30_000))
    {:ok, opts}
  end

  @impl NimblePool
  def terminate_pool(_reason, opts) do
    :persistent_term.erase({__MODULE__, opts[:name]})
    :ok
  end

  @impl NimblePool
  def init_worker(opts = pool_state) do
    {:ok, pid} =
      Worker.start(
        binary: Keyword.fetch!(opts, :binary),
        library: Keyword.fetch!(opts, :library),
        timeout: Keyword.get(opts, :timeout_ms, 30_000),
        owner: self()
      )

    {:ok, %{pid: pid, ref: Process.monitor(pid)}, pool_state}
  end

  @impl NimblePool
  def handle_checkout(:rpc, _from, %{pid: pid} = worker, pool_state) do
    if Process.alive?(pid) do
      {:ok, pid, worker, pool_state}
    else
      {:remove, :dead, pool_state}
    end
  end

  @impl NimblePool
  def handle_checkin(:ok, _from, worker, pool_state), do: {:ok, worker, pool_state}
  def handle_checkin(:dead, _from, _worker, pool_state), do: {:remove, :dead, pool_state}

  @impl NimblePool
  def handle_info({:DOWN, ref, :process, _pid, _reason}, %{ref: ref}), do: {:remove, :dead}
  def handle_info(_message, worker), do: {:ok, worker}

  @impl NimblePool
  def terminate_worker(_reason, %{pid: pid, ref: ref}, pool_state) do
    Process.demonitor(ref, [:flush])
    Worker.stop(pid)
    {:ok, pool_state}
  end
end
