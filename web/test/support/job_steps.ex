defmodule ShelfWeb.JobSteps do
  @moduledoc "Steps that tell the fake shelf what a long run does."
  use Cabbage.Feature

  defgiven ~r/^a new library made by the real shelf$/, _vars, _state do
    binary = System.fetch_env!("SHELF_BINARY")
    library = Path.join(ShelfWeb.ShelfFixtures.tmp_dir("real-jobs"), "library")
    {_, 0} = System.cmd(binary, ["init", library], stderr_to_stdout: true)
    options = Application.get_env(:shelf_web, :job_options)

    Application.put_env(
      :shelf_web,
      :job_options,
      Keyword.merge(options, binary: binary, library: library)
    )

    :ok
  end

  defgiven ~r/^fake jobs$/, _vars, _state do
    ShelfWeb.JobHelpers.setup_jobs()
  end

  # The process of the app that runs the job, not shelf: it ends without a word to the manager, as after a crash.
  defwhen ~r/^the process of the job dies$/, _vars, _state do
    for {_, pid, _, _} <- DynamicSupervisor.which_children(ShelfWeb.Jobs.Supervisor),
        is_pid(pid),
        do: Process.exit(pid, :kill)

    :ok
  end

  defgiven ~r/^shelf reindexes in the phases "(?<a>[^"]+)" and "(?<b>[^"]+)" with (?<n>\d+) works$/,
           %{a: a, b: b, n: n},
           _state do
    n = String.to_integer(n)

    job_spec("reindex", %{
      "progress" => [[a, 0, n], [a, n, n], [b, 0, n], [b, n, n]],
      "result" => %{"works" => n, "files" => n, "problems" => 0, "interrupted" => false}
    })

    :ok
  end

  defgiven ~r/^shelf answers every run with a line of its arguments$/, _vars, _state do
    all_kinds(%{"echo_args" => true})
    :ok
  end

  defgiven ~r/^shelf fails with the message "(?<text>[^"]+)" and the exit code (?<code>\d+)$/,
           %{text: text, code: code},
           _state do
    job_spec("scan", %{"log" => [text], "exit" => String.to_integer(code)})
    :ok
  end

  defgiven ~r/^shelf answers an interrupted run$/, _vars, _state do
    job_spec("scan", %{"result" => %{"interrupted" => true}, "exit" => 1})
    :ok
  end

  defgiven ~r/^shelf reindexes slowly and does not end by itself$/, _vars, _state do
    job_spec("reindex", %{
      "delay_ms" => 200,
      "progress" => [["index", 0, 10], ["index", 5, 10]],
      "hang" => true
    })

    :ok
  end

  defgiven ~r/^shelf reindexes slowly and does not end by itself, and ignores the stop$/,
           _vars,
           _state do
    job_spec("reindex", %{
      "progress" => [["index", 0, 10]],
      "hang" => true,
      "ignore_term" => true
    })

    :ok
  end

  defgiven ~r/^jobs are killed after (?<ms>\d+) ms$/, %{ms: ms}, _state do
    options = Application.get_env(:shelf_web, :job_options)

    Application.put_env(
      :shelf_web,
      :job_options,
      Keyword.put(options, :kill_after_ms, String.to_integer(ms))
    )

    :ok
  end

  defgiven ~r/^the history keeps (?<n>\d+) jobs$/, %{n: n}, _state do
    ShelfWeb.Jobs.Manager.keep_history(String.to_integer(n))
    :ok
  end
end
