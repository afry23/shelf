defmodule ShelfWeb.DashboardFeatureTest do
  use Cabbage.Feature, file: "dashboard.feature", async: false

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

  defp ensure_fixtures do
    if System.get_env("FAKE_SHELF_FIXTURES") == nil do
      use_fixtures(tmp_dir("dashboard"))
      start_pool([])
    end
  end

  defp values(pairs), do: for({value, count} <- pairs, do: %{"value" => value, "count" => count})

  defp overview(overrides) do
    Map.merge(
      %{
        "total" => 0,
        "files" => 0,
        "bytes" => 0,
        "formats" => [],
        "years" => [],
        "authors" => [],
        "publishers" => [],
        "languages" => [],
        "statuses" => [],
        "types" => [],
        "tags" => [],
        "without" => %{"tags" => 0, "year" => 0, "author" => 0, "language" => 0, "publisher" => 0}
      },
      overrides
    )
  end

  defp whole do
    overview(%{
      "total" => 12,
      "files" => 15,
      "bytes" => 1_048_576,
      "formats" => values([{"epub", 10}, {"pdf", 3}]),
      "years" => values([{"1999", 1}, {"2012", 2}, {"2019", 3}, {"2021", 4}]),
      "authors" => values([{"John Smith", 6}, {"Cy Core", 3}, {"Ann Able", 1}, {"Bo Best", 1}]),
      "publishers" => values([{"Manning", 7}, {"Packt", 1}]),
      "languages" => values([{"en", 7}, {"de", 2}]),
      "statuses" => values([{"unread", 9}, {"read", 3}]),
      "types" => values([{"book", 11}, {"paper", 1}]),
      "tags" => values([{"cloud", 4}, {"cloud/azure", 2}, {"go", 1}]),
      "without" => %{"tags" => 8, "year" => 2, "author" => 1, "language" => 3, "publisher" => 4}
    })
  end

  # What the fake counts for a selection; every other one is small.
  defp selections do
    %{
      "" => whole(),
      "format:pdf" =>
        overview(%{
          "total" => 3,
          "files" => 3,
          "formats" => values([{"pdf", 3}]),
          "years" => values([{"2012", 2}])
        }),
      "year:2010..2019" =>
        overview(%{"total" => 5, "years" => values([{"2012", 2}, {"2019", 3}])}),
      "tag:cloud" =>
        overview(%{"total" => 4, "tags" => values([{"cloud", 4}, {"cloud/azure", 2}])}),
      ~s(tag:"cloud/azure") =>
        overview(%{"total" => 2, "tags" => values([{"cloud", 2}, {"cloud/azure", 2}])})
    }
  end

  @titles %{
    "format:pdf" => "A PDF",
    ~s(author-is:"John Smith") => "By John Smith",
    "publisher-is:Manning" => "From Manning",
    "lang:de" => "Auf Deutsch",
    "status:unread" => "Not yet read",
    "type:paper" => "A Paper",
    "-has:tags" => "No Tags",
    "-has:year" => "No Year",
    "-has:author" => "No Author",
    "-has:language" => "No Language",
    "-has:publisher" => "No Publisher",
    "year:2019" => "From 2019",
    "year:2010..2019" => "From the 2010s",
    "format:pdf year:2010..2019" => "A PDF of the 2010s",
    "tag:cloud" => "Cloud Book",
    ~s(tag:"cloud/azure") => "Azure Book",
    ~s(author-is:"Ann Able") => "By Ann Able"
  }

  defp work(id, title),
    do: %{"id" => id, "title" => title, "authors" => ["Someone"], "year" => 2020}

  defp works_cases do
    second = %{
      "when" => %{"q" => "status:unread", "offset" => 20},
      "result" => %{"total" => 21, "offset" => 20, "items" => [work(@es, "On page two")]}
    }

    [second] ++
      for {q, title} <- @titles do
        total = if q == "status:unread", do: 21, else: 1

        %{
          "when" => %{"q" => q},
          "result" => %{"total" => total, "offset" => 0, "items" => [work(@kp, title)]}
        }
      end
  end

  defp stats(overrides) do
    Map.merge(
      %{
        "works" => 0,
        "readStatus" => %{"unread" => 0, "reading" => 0, "read" => 0},
        "readWithoutDate" => 0,
        "finishedByMonth" => [],
        "reading" => [],
        "recent" => []
      },
      overrides
    )
  end

  defgiven ~r/^shelf has the numbers of a small library$/, _vars, _state do
    ensure_fixtures()

    cases =
      for {q, result} <- selections(), do: %{"when" => %{"q" => q}, "result" => result}

    other = %{"when" => %{}, "result" => overview(%{"total" => 1})}
    put_fixture("stats.overview", %{"cases" => cases ++ [other]})
    put_fixture("works.browse", %{"cases" => works_cases()})
    put_fixture("stats", %{"result" => stats(%{})})
    :ok
  end

  defgiven ~r/^shelf has the numbers of an empty library$/, _vars, _state do
    ensure_fixtures()
    put_fixture("stats.overview", %{"result" => overview(%{})})
    put_fixture("stats", %{"result" => stats(%{})})
    :ok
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

  defgiven ~r/^shelf has the statistics of a library that was read in$/, _vars, _state do
    ensure_fixtures()
    put_fixture("stats.overview", %{"result" => whole()})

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

  # -- the charts

  defwhen ~r/^I follow "(?<label>[^"]+)"$/, %{label: label}, %{view: view} do
    view |> element(~s(a[aria-label="#{label}"])) |> render_click()
    :ok
  end

  defwhen ~r/^I follow "(?<label>[^"]+)" in the chart "(?<chart>[^"]+)"$/,
          %{label: label, chart: chart},
          %{view: view} do
    view |> element(~s(ul[aria-label="#{chart}"] a[aria-label="#{label}"])) |> render_click()
    :ok
  end

  defthen ~r/^the dashboard is filtered by (?<q>.+)$/, %{q: q}, %{view: view} do
    %URI{path: path, query: query} = URI.parse(assert_patch(view))
    assert path == "/stats"
    assert URI.decode_query(query || "")["q"] == q
  end

  defthen ~r/^the chart "(?<chart>[^"]+)" has the bar "(?<bar>[^"]+)"$/,
          %{chart: chart, bar: bar},
          %{view: view} do
    assert has_element?(view, ~s(ul[aria-label="#{chart}"] a[aria-label="#{bar}"]))
  end

  defthen ~r/^the chart "(?<chart>[^"]+)" has (?<n>\d+) bars$/,
          %{chart: chart, n: n},
          %{view: view} do
    assert length(ShelfWeb.LiveHelpers.items(view, chart)) == String.to_integer(n)
  end

  defthen ~r/^the main navigation has the link "(?<label>[^"]+)" to "(?<href>[^"]+)"$/,
          %{label: label, href: href},
          %{view: view} do
    link = page(view) |> LazyHTML.query(~s(nav[aria-label="Main"] > a[href="#{href}"]))
    assert String.trim(LazyHTML.text(link)) == label
  end
end
