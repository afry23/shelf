defmodule ShelfWeb.SearchFeatureTest do
  use Cabbage.Feature, file: "search.feature", async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import ShelfWeb.LiveHelpers, only: [page: 1]
  import ShelfWeb.ShelfFixtures
  import_steps(ShelfWeb.HttpSteps)
  import_steps(ShelfWeb.LiveSteps)

  @endpoint ShelfWebWeb.Endpoint

  setup do
    {:ok, %{view: nil}}
  end

  defgiven ~r/^shelf finds for the query "(?<q>[^"]+)" in mode "(?<mode>[^"]+)" these books:$/,
           %{q: q, mode: mode, table: table},
           _state do
    add_search_case(%{"q" => q, "mode" => mode}, table)
  end

  defgiven ~r/^shelf finds for the query "(?<q>[^"]+)" with the scope "(?<scope>[^"]+)" these books:$/,
           %{q: q, scope: scope, table: table},
           _state do
    add_search_case(%{"q" => q, "mode" => "fulltext", "scope" => scope}, table)
  end

  defthen ~r/^the passage "(?<where>[^"]+)" marks the word "(?<word>[^"]+)"$/,
          %{where: where, word: word},
          %{view: view} do
    marked = page(view) |> LazyHTML.query(~s([data-snippet="#{where}"] mark)) |> LazyHTML.text()
    assert marked == word
  end

  # The fake answers the first case whose parameters all match.
  defp add_search_case(match, table) do
    path = System.fetch_env!("FAKE_SHELF_FIXTURES")
    fixtures = path |> File.read!() |> JSON.decode!()
    cases = get_in(fixtures, ["search", "cases"]) || []
    result = %{"total" => length(table), "results" => Enum.map(table, &result_item/1)}
    put_fixture("search", %{"cases" => cases ++ [%{"when" => match, "result" => result}]})
    :ok
  end

  defp result_item(row) do
    %{
      "id" => row.id,
      "title" => row.title,
      "authors" => String.split(row.authors, ",", trim: true),
      "year" => String.to_integer(row.year),
      "formats" => String.split(row.formats, ",", trim: true),
      "passages" =>
        row.passages
        |> String.split(";", trim: true)
        |> Enum.map(fn passage ->
          [location, where, snippet] = String.split(passage, "::", parts: 3)

          %{
            "fileId" => "F-" <> row.id,
            "file" => "x",
            "format" => "x",
            "location" => location,
            "where" => where,
            "snippet" => snippet
          }
        end)
    }
  end
end
