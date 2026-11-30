defmodule ShelfWeb.Jobs.Job do
  @moduledoc false
  # One run of shelf as a Port. It reports every change of state to the manager, which keeps the history and
  # publishes it.
  use GenServer, restart: :temporary

  @max_line 1_000_000
  @max_messages 30

  def start_link(init), do: GenServer.start_link(__MODULE__, init)

  def cancel(pid), do: GenServer.cast(pid, :cancel)

  @impl GenServer
  def init(%{job: job, argv: argv, binary: binary, kill_after_ms: kill_after, manager: manager}) do
    port =
      Port.open({:spawn_executable, binary}, [
        :binary,
        :exit_status,
        :use_stdio,
        :stderr_to_stdout,
        :hide,
        {:line, @max_line},
        {:args, argv}
      ])

    {:os_pid, os_pid} = Port.info(port, :os_pid)
    now = System.monotonic_time(:millisecond)

    state = %{
      job: %{job | status: :running, os_pid: os_pid, phase_started: now},
      port: port,
      kill_after: kill_after,
      manager: manager,
      partial: ""
    }

    publish(state)
    {:ok, state}
  end

  @impl GenServer
  def handle_info({port, {:data, {flag, data}}}, %{port: port} = state) do
    line = state.partial <> data
    state = %{state | partial: if(flag == :noeol, do: line, else: "")}
    {:noreply, if(flag == :eol, do: handle_line(state, line), else: %{state | partial: line})}
  end

  def handle_info({port, {:exit_status, code}}, %{port: port} = state) do
    job = state.job
    status = finished_status(job, code)
    job = %{job | status: status, exit_status: code, finished_at: DateTime.utc_now(), os_pid: nil}
    publish(%{state | job: job})
    {:stop, :normal, %{state | job: job}}
  end

  def handle_info(:kill, %{job: %{os_pid: os_pid}} = state) when is_integer(os_pid) do
    signal("KILL", os_pid)
    {:noreply, state}
  end

  def handle_info(_other, state), do: {:noreply, state}

  @impl GenServer
  def handle_cast(:cancel, %{job: %{status: :running, os_pid: os_pid} = job} = state) do
    signal("TERM", os_pid)
    Process.send_after(self(), :kill, state.kill_after)
    state = %{state | job: %{job | status: :cancelling}}
    publish(state)
    {:noreply, state}
  end

  def handle_cast(:cancel, state), do: {:noreply, state}

  # -- lines

  defp handle_line(state, line) do
    case decode(line) do
      {:progress, phase, done, total} ->
        job = state.job
        now = System.monotonic_time(:millisecond)
        started = if job.phase == phase, do: job.phase_started, else: now

        job = %{
          job
          | phase: phase,
            done: done,
            total: total,
            phase_started: started,
            phase_first: if(job.phase == phase, do: job.phase_first, else: done),
            eta_ms:
              eta(
                started,
                now,
                done,
                if(job.phase == phase, do: job.phase_first, else: done),
                total
              )
        }

        publish(%{state | job: job})

      {:result, result} ->
        publish(%{state | job: %{state.job | result: result}})

      {:message, text} ->
        job = %{state.job | messages: Enum.take(state.job.messages ++ [text], -@max_messages)}
        publish(%{state | job: job})
    end
  end

  defp decode(line) do
    case JSON.decode(line) do
      {:ok, %{"phase" => phase, "done" => done, "total" => total}}
      when is_binary(phase) and is_integer(done) and is_integer(total) ->
        {:progress, phase, done, total}

      {:ok, %{} = result} ->
        {:result, result}

      _ ->
        {:message, String.trim(line)}
    end
  end

  # The time that is left in the phase, from what was done since the phase was first seen; nil until there is a rate.
  defp eta(started, now, done, first, total) do
    progressed = done - first
    elapsed = now - started

    if progressed > 0 and elapsed > 0 and total > done,
      do: round(elapsed / progressed * (total - done)),
      else: nil
  end

  defp finished_status(%{status: :cancelling}, _code), do: :cancelled
  defp finished_status(%{result: %{"interrupted" => true}}, _code), do: :cancelled
  defp finished_status(_job, 0), do: :done
  defp finished_status(_job, _code), do: :failed

  defp signal(name, os_pid) when is_integer(os_pid),
    do: System.cmd("kill", ["-" <> name, Integer.to_string(os_pid)], stderr_to_stdout: true)

  defp signal(_name, _os_pid), do: :ok

  defp publish(%{manager: manager, job: job} = state) do
    send(manager, {:job_changed, job})
    state
  end
end
