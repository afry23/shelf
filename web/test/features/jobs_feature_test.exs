defmodule ShelfWeb.JobsFeatureTest do
  use Cabbage.Feature, file: "jobs.feature", async: false

  import ShelfWeb.ShelfFixtures
  import ShelfWeb.JobHelpers, only: [job_spec: 2, all_kinds: 1]
  import_steps(ShelfWeb.HttpSteps)
  import_steps(ShelfWeb.JobSteps)

  alias ShelfWeb.Jobs

  setup do
    ShelfWeb.JobHelpers.setup_jobs()
    Jobs.subscribe()
    {:ok, %{job: nil}}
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

  defgiven ~r/^the sample works$/, _vars, _state do
    put_fixture("works", sample_works())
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

  # A slim image (debian:trixie-slim) has no program "kill", only the builtin of the shell. The PATH is back once the
  # job took the stop, so the other tests do not miss it.
  defwhen ~r/^I cancel the job while no program "kill" is on the PATH$/, _vars, %{job: id} do
    path = System.get_env("PATH")
    System.put_env("PATH", ShelfWeb.ShelfFixtures.tmp_dir("no-kill"))

    try do
      :ok = Jobs.cancel(id)
      await_until(id, &(&1.status != :running))
    after
      System.put_env("PATH", path)
    end

    :ok
  end

  defthen ~r/^cancelling the job is refused as "(?<kind>[^"]+)"$/, %{kind: kind}, %{job: id} do
    kind = String.to_atom(kind)
    assert {:error, {^kind, _}} = Jobs.cancel(id)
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
