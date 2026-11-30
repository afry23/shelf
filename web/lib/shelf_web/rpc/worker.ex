defmodule ShelfWeb.Rpc.Worker do
  @moduledoc """
  One `shelf rpc` child process, owned through a Port.

  The worker is not linked to anything: the pool monitors it and it monitors the pool. It sends `status` at the
  start and refuses a protocol other than 1. A call that times out ends the worker (and its child), because shelf
  would otherwise go on with the old request and the next answer would come late.
  """
  use GenServer

  require Logger

  @protocol 1
  @max_line 8 * 1024 * 1024
  # The first answer may take long: a process that starts cold (the runtime, the index) is not a slow call.
  @startup_ms 15_000

  def start(opts), do: GenServer.start(__MODULE__, opts)

  def call(pid, method, params, timeout) do
    GenServer.call(pid, {:call, method, params, timeout}, :infinity)
  catch
    :exit, _ -> {:error, {:unavailable, "the rpc process ended"}}
  end

  def stop(pid) do
    GenServer.stop(pid, :normal, 5_000)
  catch
    :exit, _ -> :ok
  end

  @impl GenServer
  def init(opts) do
    Process.monitor(opts[:owner])

    state = %{
      opts: opts,
      port: nil,
      os_pid: nil,
      next_id: 1,
      pending: nil,
      buffer: [],
      failed: nil,
      stuck: false
    }

    {:ok, state, {:continue, :open}}
  end

  @impl GenServer
  def handle_continue(:open, %{opts: opts} = state) do
    binary = opts[:binary]

    if File.regular?(binary) do
      port =
        Port.open({:spawn_executable, binary}, [
          :binary,
          :exit_status,
          :use_stdio,
          :hide,
          {:line, @max_line},
          {:args, ["rpc", "--library", opts[:library]]}
        ])

      {:os_pid, os_pid} = Port.info(port, :os_pid)
      state = %{state | port: port, os_pid: os_pid}
      handshake(state)
    else
      {:noreply, %{state | failed: "cannot start #{binary}: no such file"}}
    end
  end

  # The first request is `status`; its answer is read here so that a mismatch is seen at the start.
  defp handshake(state) do
    {:noreply,
     send_request(state, "status", %{}, max(state.opts[:timeout], @startup_ms), :handshake)}
  end

  @impl GenServer
  def handle_call({:call, _method, _params, _timeout}, _from, %{failed: reason} = state)
      when reason != nil do
    {:stop, :normal, {:error, {:unavailable, reason}}, state}
  end

  def handle_call({:call, method, params, timeout}, from, %{pending: nil} = state) do
    {:noreply, send_request(state, method, params, timeout, from)}
  end

  def handle_call({:call, method, params, timeout}, from, %{pending: {:handshake, _, _}} = state) do
    # The handshake is still open: answer once it is done.
    Process.send_after(self(), {:retry, method, params, timeout, from}, 20)
    {:noreply, state}
  end

  @impl GenServer
  def handle_info({:retry, method, params, timeout, from}, state) do
    handle_call({:call, method, params, timeout}, from, state)
    |> case do
      {:noreply, state} -> {:noreply, state}
      {:stop, reason, reply, state} -> GenServer.reply(from, reply) && {:stop, reason, state}
    end
  end

  def handle_info({port, {:data, {:noeol, part}}}, %{port: port} = state) do
    {:noreply, %{state | buffer: [state.buffer | part]}}
  end

  def handle_info({port, {:data, {:eol, part}}}, %{port: port} = state) do
    line = IO.iodata_to_binary([state.buffer | part])
    handle_line(line, %{state | buffer: []})
  end

  def handle_info({port, {:exit_status, status}}, %{port: port} = state) do
    reason = "shelf rpc ended with exit code #{status}"
    state = %{state | port: nil, os_pid: nil}
    fail_pending(state, {:unavailable, reason})
    {:stop, :normal, state}
  end

  def handle_info({:timeout, id}, %{pending: {_, %{id: id}, _}} = state) do
    {kind, _meta, from} = state.pending
    reply(kind, from, {:error, {:timeout, "no answer in time"}})
    {:stop, :normal, %{state | pending: nil, stuck: true}}
  end

  def handle_info({:timeout, _}, state), do: {:noreply, state}
  def handle_info({:DOWN, _, :process, _, _}, state), do: {:stop, :normal, state}
  def handle_info(_other, state), do: {:noreply, state}

  @impl GenServer
  def terminate(_reason, %{port: port, os_pid: os_pid, stuck: stuck}) do
    # Closing the port ends its input, which is how shelf rpc ends by itself. Only a child that is in the
    # middle of a request that timed out gets SIGTERM.
    if os_pid && stuck,
      do: System.cmd("kill", ["-TERM", Integer.to_string(os_pid)], stderr_to_stdout: true)

    if port && Port.info(port), do: Port.close(port)
    :ok
  catch
    _, _ -> :ok
  end

  # -- the wire

  defp send_request(state, method, params, timeout, from) do
    id = state.next_id
    line = JSON.encode_to_iodata!(%{"id" => id, "method" => method, "params" => params})
    Port.command(state.port, [line, ?\n])
    timer = Process.send_after(self(), {:timeout, id}, timeout)
    kind = if from == :handshake, do: :handshake, else: {:call, from}
    %{state | next_id: id + 1, pending: {kind_tag(kind), %{id: id, timer: timer}, from}}
  end

  defp kind_tag(:handshake), do: :handshake
  defp kind_tag({:call, _}), do: :call

  defp handle_line(line, state) do
    case JSON.decode(line) do
      {:ok, %{"id" => id} = answer} ->
        case state.pending do
          {kind, %{id: ^id, timer: timer}, from} ->
            Process.cancel_timer(timer)
            finish(kind, from, answer, %{state | pending: nil})

          _ ->
            Logger.warning("rpc: an answer with an unknown id #{inspect(id)} was dropped")
            {:noreply, state}
        end

      _ ->
        Logger.warning("rpc: a line that is not JSON was dropped")
        {:noreply, state}
    end
  end

  defp finish(:handshake, _from, answer, state) do
    case translate(answer) do
      {:ok, %{"protocol" => @protocol}} ->
        {:noreply, state}

      {:ok, other} ->
        {:noreply,
         %{
           state
           | failed:
               "shelf speaks protocol #{inspect(other["protocol"])}, the app needs protocol #{@protocol}"
         }}

      {:error, {_, message}} ->
        {:noreply, %{state | failed: "the first call failed: #{message}"}}
    end
  end

  defp finish(:call, from, answer, state) do
    GenServer.reply(from, translate(answer))
    {:noreply, state}
  end

  defp translate(%{"result" => result}), do: {:ok, result}

  defp translate(%{"error" => %{"kind" => kind, "message" => message}}),
    do: {:error, {kind_atom(kind), message}}

  defp translate(_), do: {:error, {:failed, "an answer without result or error"}}

  defp kind_atom("NotFound"), do: :not_found
  defp kind_atom("Conflict"), do: :conflict
  defp kind_atom("Failed"), do: :failed
  defp kind_atom("Invalid"), do: :invalid
  defp kind_atom("Index"), do: :index
  defp kind_atom(_), do: :failed

  defp fail_pending(%{pending: nil}, _), do: :ok
  defp fail_pending(%{pending: {kind, _, from}}, error), do: reply(kind, from, {:error, error})

  defp reply(:handshake, _from, _error), do: :ok
  defp reply(:call, from, result), do: GenServer.reply(from, result)
end
