defmodule ShelfWeb.Jobs.Manager do
  @moduledoc false
  # Owns the history of the jobs and the locks, starts the jobs under a DynamicSupervisor and publishes every change.
  use GenServer

  alias ShelfWeb.Jobs
  alias ShelfWeb.Jobs.Job

  def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  def start(kind, opts), do: GenServer.call(__MODULE__, {:start, kind, opts})
  def cancel(id), do: GenServer.call(__MODULE__, {:cancel, id})
  def list, do: GenServer.call(__MODULE__, :list)
  def get(id), do: GenServer.call(__MODULE__, {:get, id})
  def reset, do: GenServer.call(__MODULE__, :reset)
  def keep_history(n), do: GenServer.call(__MODULE__, {:history, n})

  # The rpc client asks for every call that writes: a lookup must not fail when the manager is not there.
  def locked do
    GenServer.call(__MODULE__, :locked)
  catch
    :exit, _ -> nil
  end

  @impl GenServer
  def init(opts) do
    {:ok, %{jobs: %{}, order: [], pids: %{}, history: Keyword.get(opts, :history, 50), next: 1}}
  end

  @impl GenServer
  def handle_call({:start, kind, opts}, _from, state) do
    with {:ok, spec} <- fetch_kind(kind),
         :ok <- check_lock(state, kind, spec),
         {:ok, args} <- Jobs.args(kind, opts) do
      {:reply, {:ok, id}, state} = launch(state, kind, spec, args)
      {:reply, {:ok, id}, state}
    else
      {:error, _} = error -> {:reply, error, state}
    end
  end

  def handle_call({:cancel, id}, _from, state) do
    case state.pids[id] do
      nil ->
        {:reply, {:error, {:not_found, "no job runs with the ID #{id}"}}, state}

      pid ->
        Job.cancel(pid)
        {:reply, :ok, state}
    end
  end

  def handle_call(:list, _from, state),
    do: {:reply, Enum.map(state.order, &state.jobs[&1]), state}

  def handle_call({:get, id}, _from, state), do: {:reply, state.jobs[id], state}

  def handle_call(:locked, _from, state) do
    label =
      Enum.find_value(state.jobs, fn {_id, job} ->
        if running?(job) and Jobs.kind(job.kind).exclusive, do: job.label
      end)

    {:reply, label, state}
  end

  def handle_call({:history, n}, _from, state), do: {:reply, :ok, trim(%{state | history: n})}

  def handle_call(:reset, _from, state) do
    for {id, pid} <- state.pids do
      DynamicSupervisor.terminate_child(ShelfWeb.Jobs.Supervisor, pid)
      # The port closes with its owner, but a run that waits for nothing would go on.
      if job = state.jobs[id], do: ShelfWeb.OsProcess.signal("KILL", job.os_pid)
    end

    {:reply, :ok, %{state | jobs: %{}, order: [], pids: %{}}}
  end

  @impl GenServer
  def handle_info({:job_changed, job}, state) do
    state = put_job(state, job)
    Phoenix.PubSub.broadcast(ShelfWeb.PubSub, Jobs.topic(), {:job, job})
    {:noreply, state}
  end

  # A job that ends tells its last state first. One whose process died without that would stay "running" for good,
  # and no one could cancel it: it ends as failed, and its run of shelf, which may still go on, gets SIGTERM.
  def handle_info({:DOWN, _ref, :process, pid, reason}, state) do
    {gone, pids} = Enum.split_with(state.pids, fn {_id, p} -> p == pid end)
    state = %{state | pids: Map.new(pids)}

    state =
      Enum.reduce(gone, state, fn {id, _pid}, state ->
        case state.jobs[id] do
          %{} = job -> if running?(job), do: died(state, job, reason), else: state
          nil -> state
        end
      end)

    {:noreply, state}
  end

  def handle_info(_other, state), do: {:noreply, state}

  # -- starting

  defp fetch_kind(kind) do
    if kind in Jobs.kinds(),
      do: {:ok, Jobs.kind(kind)},
      else: {:error, {:invalid, "unknown job #{inspect(kind)}"}}
  end

  defp check_lock(state, kind, spec) do
    running = Enum.filter(state.jobs, fn {_, job} -> running?(job) end)

    cond do
      Enum.any?(running, fn {_, job} -> job.kind == kind end) ->
        {:error, {:conflict, "#{spec.label} is already running"}}

      spec.exclusive ->
        case Enum.find(running, fn {_, job} -> Jobs.kind(job.kind).exclusive end) do
          nil -> :ok
          {_, job} -> {:error, {:conflict, "#{job.label} running"}}
        end

      true ->
        :ok
    end
  end

  defp launch(state, kind, spec, args) do
    options = Application.get_env(:shelf_web, :job_options, [])
    binary = options[:binary] || ShelfWeb.Settings.all().shelf.binary
    library = options[:library] || ShelfWeb.Settings.library()
    id = "job-" <> Integer.to_string(state.next)

    job = %{
      id: id,
      kind: kind,
      label: spec.label,
      args: args,
      status: :starting,
      phase: nil,
      done: 0,
      total: 0,
      phase_started: nil,
      phase_first: 0,
      eta_ms: nil,
      result: nil,
      messages: [],
      exit_status: nil,
      os_pid: nil,
      started_at: DateTime.utc_now(),
      finished_at: nil
    }

    argv = args ++ ["--json", "--progress", "ndjson", "--library", library]

    init = %{
      job: job,
      argv: argv,
      binary: binary,
      kill_after_ms: options[:kill_after_ms] || 10_000,
      manager: self()
    }

    case DynamicSupervisor.start_child(ShelfWeb.Jobs.Supervisor, {Job, init}) do
      {:ok, pid} ->
        Process.monitor(pid)
        state = %{state | next: state.next + 1, pids: Map.put(state.pids, id, pid)}
        {:reply, {:ok, id}, state}

      {:error, reason} ->
        failed = %{
          job
          | status: :failed,
            finished_at: DateTime.utc_now(),
            messages: [inspect(reason)]
        }

        state = put_job(%{state | next: state.next + 1}, failed)
        Phoenix.PubSub.broadcast(ShelfWeb.PubSub, Jobs.topic(), {:job, failed})
        {:reply, {:ok, id}, state}
    end
  end

  defp died(state, job, reason) do
    ShelfWeb.OsProcess.signal("TERM", job.os_pid)

    job = %{
      job
      | status: :failed,
        os_pid: nil,
        finished_at: DateTime.utc_now(),
        messages: job.messages ++ ["the job ended unexpectedly: #{inspect(reason)}"]
    }

    Phoenix.PubSub.broadcast(ShelfWeb.PubSub, Jobs.topic(), {:job, job})
    put_job(state, job)
  end

  defp running?(job), do: job.status in [:starting, :running, :cancelling]

  defp put_job(state, job) do
    order = if job.id in state.order, do: state.order, else: [job.id | state.order]
    jobs = Map.put(state.jobs, job.id, job)
    trim(%{state | jobs: jobs, order: order})
  end

  # The history keeps the newest finished jobs; a running job is never dropped.
  defp trim(%{order: order, jobs: jobs, history: keep} = state) do
    finished = Enum.reject(order, &running?(jobs[&1]))
    drop = finished |> Enum.drop(keep)
    %{state | order: order -- drop, jobs: Map.drop(jobs, drop)}
  end
end
