defmodule ShelfWeb.JobHelpers do
  @moduledoc "The fake shelf as the program of the jobs, and the fixtures that tell it what a run does."

  import ShelfWeb.ShelfFixtures

  alias ShelfWeb.Jobs

  @doc "Fixtures, a pool and the job options that point at the fake; undone after the test."
  def setup_jobs(kill_after_ms \\ 5_000) do
    use_fixtures(tmp_dir("jobs"))
    start_pool([])

    previous = Application.get_env(:shelf_web, :job_options)

    Application.put_env(:shelf_web, :job_options,
      binary: fake_binary(),
      library: "/library",
      kill_after_ms: kill_after_ms
    )

    Jobs.reset()

    ExUnit.Callbacks.on_exit(fn ->
      Jobs.reset()

      if previous,
        do: Application.put_env(:shelf_web, :job_options, previous),
        else: Application.delete_env(:shelf_web, :job_options)
    end)

    :ok
  end

  @doc "Tells the fake what the run with these arguments (before `--json`) does."
  def job_spec(key, spec) do
    path = System.fetch_env!("FAKE_SHELF_FIXTURES")
    map = path |> File.read!() |> JSON.decode!()
    jobs = Map.get(map, "jobs", %{})
    File.write!(path, JSON.encode!(Map.put(map, "jobs", Map.put(jobs, key, spec))))
  end

  @doc "Polls until the function returns something true; fails after the time."
  def eventually(fun, timeout \\ 5_000) do
    cond do
      result = fun.() ->
        result

      timeout <= 0 ->
        ExUnit.Assertions.flunk("it did not happen in time")

      true ->
        Process.sleep(20)
        eventually(fun, timeout - 20)
    end
  end

  @doc "The same run for every kind of job."
  def all_kinds(spec) do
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
end
