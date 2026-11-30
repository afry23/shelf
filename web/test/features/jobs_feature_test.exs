defmodule ShelfWeb.JobsFeatureTest do
  use Cabbage.Feature, file: "jobs.feature", async: false

  import ShelfWeb.ShelfFixtures
  import_steps(ShelfWeb.HttpSteps)

  alias ShelfWeb.Jobs

  setup do
    use_fixtures(tmp_dir("jobs"))
    start_pool([])

    previous = Application.get_env(:shelf_web, :job_options)

    Application.put_env(:shelf_web, :job_options,
      binary: fake_binary(),
      library: "/library",
      kill_after_ms: 5_000
    )

    Jobs.reset()
    Jobs.subscribe()

    on_exit(fn ->
      Jobs.reset()

      if previous,
        do: Application.put_env(:shelf_web, :job_options, previous),
        else: Application.delete_env(:shelf_web, :job_options)
    end)

    {:ok, %{job: nil}}
  end

  defp job_spec(key, spec) do
    path = System.fetch_env!("FAKE_SHELF_FIXTURES")
    map = path |> File.read!() |> JSON.decode!()
    jobs = Map.get(map, "jobs", %{})
    File.write!(path, JSON.encode!(Map.put(map, "jobs", Map.put(jobs, key, spec))))
  end

  defp all_kinds(spec) do
    for key <- [
          "reindex",
          "reindex --metadata-only",
          "reindex --embeddings",
          "scan",
          "covers",
          "model install"
        ],
        do: job_spec(key, spec)

    job_spec("import --move --paper /books/new", spec)
  end

  # The events stay in the mailbox for the step that looks at them, so a wait polls the manager.
  defp await_until(id, fun, timeout \\ 5_000) do
    job = Jobs.get(id)

    cond do
      job && fun.(job) ->
        job

      timeout <= 0 ->
        flunk("the job #{id} did not get there: #{inspect(job)}")

      true ->
        Process.sleep(20)
        await_until(id, fun, timeout - 20)
    end
  end

  defgiven ~r/^a new library made by the real shelf$/, _vars, _state do
    binary = System.fetch_env!("SHELF_BINARY")
    library = Path.join(tmp_dir("real-jobs"), "library")
    {_, 0} = System.cmd(binary, ["init", library], stderr_to_stdout: true)
    options = Application.get_env(:shelf_web, :job_options)

    Application.put_env(
      :shelf_web,
      :job_options,
      Keyword.merge(options, binary: binary, library: library)
    )

    :ok
  end

  defgiven ~r/^the sample works$/, _vars, _state do
    put_fixture("works", sample_works())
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

  defwhen ~r/^I start the job "import" without a path$/, _vars, _state do
    {:ok, %{start_result: Jobs.start(:import, [])}}
  end

  defwhen ~r/^I start the job "(?<kind>[^"]+)"$/, %{kind: kind}, _state do
    {:ok, id} = Jobs.start(String.to_atom(kind))
    {:ok, %{job: id}}
  end

  defwhen ~r/^I start the job "import" for the path "(?<path>[^"]+)" that moves the files as a "(?<as>[^"]+)"$/,
          %{path: path, as: as},
          _state do
    {:ok, id} = Jobs.start(:import, path: path, move: true, as: as)
    {:ok, %{job: id}}
  end

  defwhen ~r/^the job runs$/, _vars, %{job: id} do
    await_until(id, &(&1.status == :running and &1.phase != nil))
    :ok
  end

  defwhen ~r/^I cancel the job$/, _vars, %{job: id} do
    :ok = Jobs.cancel(id)
    :ok
  end

  defthen ~r/^the job ends as "(?<status>[^"]+)"$/, %{status: status}, %{job: id} do
    status = String.to_atom(status)
    assert await_until(id, &(&1.status == status)).status == status
  end

  defthen ~r/^the job is in the phase "(?<phase>[^"]+)" with (?<done>\d+) of (?<total>\d+) done$/,
          %{phase: phase, done: done, total: total},
          %{job: id} do
    {done, total} = {String.to_integer(done), String.to_integer(total)}
    job = await_until(id, &(&1.phase == phase and &1.done == done and &1.total == total))
    assert {job.phase, job.done, job.total} == {phase, done, total}
  end

  defthen ~r/^the result of the job has the number (?<n>\d+) as "(?<key>[^"]+)"$/,
          %{n: n, key: key},
          %{job: id} do
    assert Jobs.get(id).result[key] == String.to_integer(n)
  end

  defthen ~r/^the progress was published in order "(?<steps>[^"]+)"$/,
          %{steps: expected},
          %{job: id} do
    seen =
      drain(id, [])
      |> Enum.filter(& &1.phase)
      |> Enum.map(&"#{&1.phase} #{&1.done}/#{&1.total}")
      |> Enum.dedup()

    assert Enum.join(seen, ", ") == expected
  end

  defp drain(id, acc) do
    receive do
      {:job, %{id: ^id} = job} -> drain(id, [job | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  defthen ~r/^the job has the message "(?<text>[^"]+)"$/, %{text: text}, %{job: id} do
    assert Enum.any?(Jobs.get(id).messages, &String.contains?(&1, text)),
           "no message with #{text}: #{inspect(Jobs.get(id).messages)}"
  end

  defthen ~r/^the job is refused as "(?<kind>[^"]+)" with "(?<text>[^"]+)"$/,
          %{kind: kind, text: text},
          %{start_result: result} do
    assert {:error, {String.to_atom(kind), text}} == result
  end

  defthen ~r/^starting the job "(?<kind>[^"]+)" is refused as "(?<error>[^"]+)" with "(?<text>[^"]+)"$/,
          %{kind: kind, error: error, text: text},
          _state do
    assert Jobs.start(String.to_atom(kind)) == {:error, {String.to_atom(error), text}}
  end

  defthen ~r/^starting the job "import" with the path "(?<path>[^"]+)" is refused as "(?<error>[^"]+)" with "(?<text>[^"]+)"$/,
          %{path: path, error: error, text: text},
          _state do
    assert Jobs.start(:import, path: path) == {:error, {String.to_atom(error), text}}
  end

  defthen ~r/^the job has an estimate of the time left$/, _vars, %{job: id} do
    job = await_until(id, &is_integer(&1.eta_ms))
    assert job.eta_ms > 0
  end

  defthen ~r/^the job "(?<kind>[^"]+)" can be started$/, %{kind: kind}, _state do
    assert {:ok, _} = Jobs.start(String.to_atom(kind))
    :ok
  end

  defthen ~r/^the rpc call "(?<method>[^"]+)" is refused with "(?<text>[^"]+)"$/,
          %{method: method, text: text},
          _state do
    assert ShelfWeb.Rpc.call(method, %{"id" => "x", "patch" => %{}}) ==
             {:error, {:conflict, text}}
  end

  defthen ~r/^the rpc call "(?<method>[^"]+)" is answered$/, %{method: method}, _state do
    refute match?(
             {:error, {:conflict, _}},
             ShelfWeb.Rpc.call(method, %{"id" => "01J9Z3K0000000000000000001", "patch" => %{}})
           )
  end

  defthen ~r/^the history has the jobs "(?<labels>[^"]+)"$/, %{labels: labels}, _state do
    assert Jobs.list() |> Enum.map_join(", ", & &1.label) == labels
  end
end
