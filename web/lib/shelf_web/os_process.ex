defmodule ShelfWeb.OsProcess do
  @moduledoc """
  Sends a signal to a process of the operating system, such as a run of shelf behind a Port.

  Erlang has no call for it, and a slim image (`debian:trixie-slim`) has no program `kill`, only the builtin of the
  shell; so the signal goes through `/bin/sh`.
  """

  @signals ~w(TERM KILL)

  @spec signal(String.t(), integer | nil) :: :ok | {:error, String.t()}
  def signal(name, os_pid) when name in @signals and is_integer(os_pid) and os_pid > 0 do
    case System.cmd("/bin/sh", ["-c", "kill -#{name} #{os_pid}"], stderr_to_stdout: true) do
      {_, 0} -> :ok
      {output, _} -> {:error, String.trim(output)}
    end
  rescue
    error -> {:error, Exception.message(error)}
  end

  def signal(_name, _os_pid), do: :ok
end
