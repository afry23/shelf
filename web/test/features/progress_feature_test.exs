defmodule ShelfWeb.ProgressFeatureTest do
  use Cabbage.Feature, file: "progress.feature", async: false

  import ShelfWeb.ShelfFixtures
  import_steps(ShelfWeb.HttpSteps)

  setup do
    {:ok, %{answer: nil}}
  end

  defgiven ~r/^the sample works$/, _vars, _state do
    use_fixtures(tmp_dir("progress"))
    put_fixture("works", sample_works())
    start_pool([])
    :ok
  end

  defgiven ~r/^shelf keeps the place "(?<locator>[^"]+)" of the file "(?<file>[^"]+)"$/,
           %{locator: locator, file: file},
           _state do
    put_fixture("files.progress", %{
      "cases" => [
        %{
          "when" => %{"id" => file, "locator" => locator},
          "result" => %{"locator" => locator, "updatedAt" => "2026-02-01T00:00:00Z"}
        }
      ]
    })

    :ok
  end

  defgiven ~r/^shelf answers "(?<method>[^"]+)" with the error "(?<kind>[^"]+)" and the message "(?<message>[^"]+)"$/,
           %{method: method, kind: kind, message: message},
           _state do
    put_fixture(method, %{"error" => %{"kind" => kind, "message" => message}})
    :ok
  end

  defgiven ~r/^a pool of rpc processes that cannot start$/, _vars, _state do
    use_fixtures(tmp_dir("progress"))
    start_pool(binary: "/no/such/shelf")
    :ok
  end
end
