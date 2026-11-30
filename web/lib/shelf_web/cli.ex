defmodule ShelfWeb.Cli do
  @moduledoc """
  A short run of the shelf command line (`trash empty`, `citekeys`, `import-bib`): started as a process of its own,
  waited for, its JSON answer returned. Long runs are jobs (`ShelfWeb.Jobs`).

  `run/2` appends `--json --library <library>`. It returns `{:ok, object}` when the exit code is 0 and the output
  holds a JSON object, and `{:error, {:failed, message}}` otherwise, with what the command wrote as the message.
  """

  @timeout 120_000

  @spec run([String.t()], keyword) ::
          {:ok, map} | {:error, {:failed | :timeout | :unavailable, String.t()}}
  def run(args, opts \\ []) do
    options = Application.get_env(:shelf_web, :job_options, [])
    binary = opts[:binary] || options[:binary] || ShelfWeb.Settings.all().shelf.binary
    library = opts[:library] || options[:library] || ShelfWeb.Settings.library()
    timeout = Keyword.get(opts, :timeout, @timeout)

    if File.regular?(binary) do
      task =
        Task.async(fn ->
          System.cmd(binary, args ++ ["--json", "--library", library], stderr_to_stdout: true)
        end)

      case Task.yield(task, timeout) || Task.shutdown(task, :brutal_kill) do
        {:ok, {output, 0}} -> parse(output)
        {:ok, {output, code}} -> {:error, {:failed, message(output, code)}}
        _ -> {:error, {:timeout, "shelf did not answer in #{div(timeout, 1000)} s"}}
      end
    else
      {:error, {:unavailable, "cannot start #{binary}: no such file"}}
    end
  end

  defp parse(output) do
    case output |> lines() |> Enum.find_value(&object/1) do
      nil -> {:error, {:failed, message(output, 0)}}
      result -> {:ok, result}
    end
  end

  defp object(line) do
    case JSON.decode(line) do
      {:ok, %{} = object} -> object
      _ -> nil
    end
  end

  defp lines(output), do: output |> String.split("\n", trim: true) |> Enum.map(&String.trim/1)

  # What the command wrote, without the lines of JSON; "error: " at the start is taken off.
  defp message(output, code) do
    text =
      output
      |> lines()
      |> Enum.reject(&(object(&1) != nil))
      |> Enum.map(&String.replace_prefix(&1, "error: ", ""))
      |> Enum.join(" ")

    if text == "", do: "shelf ended with the exit code #{code}", else: text
  end
end
