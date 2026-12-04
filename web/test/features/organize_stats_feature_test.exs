defmodule ShelfWeb.OrganizeStatsFeatureTest do
  use Cabbage.Feature, file: "organize-stats.feature", async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import ShelfWeb.LiveHelpers, only: [page: 1]
  import ShelfWeb.ShelfFixtures
  import_steps(ShelfWeb.HttpSteps)
  import_steps(ShelfWeb.LiveSteps)

  @endpoint ShelfWebWeb.Endpoint

  @kp "01J9Z3K0000000000000000001"
  @es "01J9Z3K0000000000000000002"

  setup do
    {:ok, %{view: nil}}
  end

  defp fixtures do
    System.fetch_env!("FAKE_SHELF_FIXTURES") |> File.read!() |> JSON.decode!()
  end

  defp ensure_fixtures do
    if System.get_env("FAKE_SHELF_FIXTURES") == nil do
      use_fixtures(tmp_dir("organize"))
      start_pool([])
    end
  end

  # -- organize

  defp preview(pattern, files, works, unchanged, undo) do
    %{
      "pattern" => pattern,
      "files" => files,
      "works" => works,
      "unchanged" => unchanged,
      "truncated" => false,
      "moves" =>
        for i <- 1..files//1 do
          %{"id" => "f#{i}", "from" => "Old/file-#{i}.epub", "to" => "New/file-#{i}.epub"}
        end,
      "collisions" => [],
      "nextUndo" => undo
    }
  end

  # The fake answers the first case whose parameters match. The case without a pattern answers the first load.
  defp add_preview(result) do
    ensure_fixtures()
    cases = get_in(fixtures(), ["organize.preview", "cases"]) || []
    specific = %{"when" => %{"pattern" => result["pattern"]}, "result" => result}
    default = Enum.find(cases, &(&1["when"] == %{})) || %{"when" => %{}, "result" => result}

    put_fixture("organize.preview", %{
      "cases" => Enum.reject(cases, &(&1["when"] == %{})) ++ [specific, default]
    })

    :ok
  end

  defgiven ~r/^shelf would move (?<files>\d+) files of (?<works>\d+) works and leave (?<same>\d+) where they are with the pattern "(?<pattern>[^"]+)"$/,
           %{files: files, works: works, same: same, pattern: pattern},
           _state do
    add_preview(
      preview(
        pattern,
        String.to_integer(files),
        String.to_integer(works),
        String.to_integer(same),
        nil
      )
    )
  end

  defgiven ~r/^shelf would move (?<files>\d+) files of (?<works>\d+) works and leave (?<same>\d+) where they are with the pattern "(?<pattern>[^"]+)" and the undo "(?<undo>[^"]+)"$/,
           %{files: files, works: works, same: same, pattern: pattern, undo: undo},
           _state do
    add_preview(
      preview(
        pattern,
        String.to_integer(files),
        String.to_integer(works),
        String.to_integer(same),
        undo
      )
    )
  end

  defgiven ~r/^shelf lists the collision "(?<from>[^"]+)" for "(?<to>[^"]+)" because "(?<reason>[^"]+)"$/,
           %{from: from, to: to, reason: reason},
           _state do
    cases =
      for c <- fixtures()["organize.preview"]["cases"] do
        put_in(c, ["result", "collisions"], [
          %{"id" => "c1", "from" => from, "to" => to, "reason" => reason}
        ])
      end

    put_fixture("organize.preview", %{"cases" => cases})
    :ok
  end

  defgiven ~r/^shelf moves the files with the pattern "(?<pattern>[^"]+)" and leaves one in place$/,
           %{pattern: pattern},
           _state do
    put_fixture("organize.apply", %{
      "cases" => [
        %{
          "when" => %{"pattern" => pattern},
          "result" => %{
            "pattern" => pattern,
            "files" => 2,
            "works" => 2,
            "unchanged" => 1,
            "collisions" => [
              %{
                "id" => "c1",
                "from" => "Old/x.epub",
                "to" => "New/x.epub",
                "reason" => "the target is taken"
              }
            ]
          }
        }
      ]
    })

    :ok
  end

  defgiven ~r/^shelf undoes the last "(?<label>[^"]+)" run and keeps "(?<path>[^"]+)" because "(?<reason>[^"]+)"$/,
           %{label: label, path: path, reason: reason},
           _state do
    put_fixture("undo", %{
      "result" => %{
        "label" => label,
        "reverted" => 2,
        "skipped" => [%{"path" => path, "reason" => reason}]
      }
    })

    :ok
  end

  defwhen ~r/^I try the pattern "(?<pattern>[^"]+)"$/, %{pattern: pattern}, %{view: view} do
    view |> form("#pattern-form", %{"pattern" => pattern}) |> render_submit()
    :ok
  end

  defthen ~r/^the "Pattern" field holds "(?<value>[^"]+)"$/, %{value: value}, %{view: view} do
    assert page(view)
           |> LazyHTML.query(~s(#pattern-form input[name=pattern]))
           |> LazyHTML.attribute("value") == [value]
  end

  # -- statistics

  defthen ~r/^the month "(?<month>[^"]+)" has (?<n>\d+) books$/,
          %{month: month, n: n},
          %{view: view} do
    rows =
      page(view)
      |> LazyHTML.query(~s(ul[aria-label="Finished by month"] > li))
      |> LazyHTML.to_tree()
      |> Enum.map(fn li ->
        spans = [li] |> LazyHTML.from_tree() |> LazyHTML.query("span.tabular-nums")

        [name, count] =
          spans |> LazyHTML.to_tree() |> Enum.map(&(LazyHTML.from_tree([&1]) |> LazyHTML.text()))

        {name, count}
      end)

    assert {month, n} in rows
  end

  defp stats(overrides) do
    Map.merge(
      %{
        "works" => 0,
        "files" => 0,
        "bytes" => 0,
        "authors" => 0,
        "tags" => 0,
        "readStatus" => %{"unread" => 0, "reading" => 0, "read" => 0},
        "formats" => [],
        "languages" => [],
        "readWithoutDate" => 0,
        "finishedByMonth" => [],
        "reading" => [],
        "recent" => []
      },
      overrides
    )
  end

  defgiven ~r/^shelf has the statistics of an unread library$/, _vars, _state do
    ensure_fixtures()
    put_fixture("stats", %{"result" => stats(%{})})
    :ok
  end

  defgiven ~r/^shelf has the statistics of a library that was read in$/, _vars, _state do
    ensure_fixtures()

    put_fixture("stats", %{
      "result" =>
        stats(%{
          "works" => 3,
          "files" => 4,
          "bytes" => 1_048_576,
          "authors" => 2,
          "tags" => 5,
          "readStatus" => %{"unread" => 1, "reading" => 1, "read" => 1},
          "formats" => [%{"format" => "epub", "files" => 3}, %{"format" => "pdf", "files" => 1}],
          "languages" => [%{"language" => "en", "works" => 3}],
          "readWithoutDate" => 2,
          "finishedByMonth" => [
            %{"month" => "2026-01", "works" => 2},
            %{"month" => "2026-03", "works" => 1}
          ],
          "reading" => [
            %{
              "id" => @kp,
              "title" => "Kubernetes Patterns",
              "status" => "reading",
              "lastReadAt" => "2026-03-05T10:00:00Z"
            }
          ],
          "recent" => [
            %{
              "id" => @es,
              "title" => "Event Sourcing in Practice",
              "status" => "read",
              "lastReadAt" => "2026-02-01T10:00:00Z"
            }
          ]
        })
    })

    :ok
  end

  # -- health check

  defp check(id, status, summary, count, examples, hint),
    do: %{
      "id" => id,
      "status" => status,
      "summary" => summary,
      "count" => count,
      "examples" => examples,
      "hint" => hint
    }

  defgiven ~r/^shelf has a health report with no findings$/, _vars, _state do
    ensure_fixtures()

    put_fixture("doctor", %{
      "result" => %{
        "works" => 3,
        "errors" => 0,
        "warnings" => 0,
        "notes" => 0,
        "checks" => [check("sidecars", "ok", "Every sidecar can be read", 0, [], nil)]
      }
    })

    :ok
  end

  defgiven ~r/^shelf has a health report with an error and a warning$/, _vars, _state do
    ensure_fixtures()

    put_fixture("doctor", %{
      "result" => %{
        "works" => 3,
        "errors" => 1,
        "warnings" => 1,
        "notes" => 0,
        "checks" => [
          check(
            "sidecars",
            "error",
            "A sidecar cannot be read",
            2,
            [%{"id" => "w1", "title" => "Broken Book", "detail" => "line 3"}],
            "Run shelf reindex"
          ),
          check("index", "warning", "Index is behind", 1, [], nil),
          check("files", "ok", "Every file is there", 0, [], nil)
        ]
      }
    })

    :ok
  end
end
