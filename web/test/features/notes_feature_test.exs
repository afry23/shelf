defmodule ShelfWeb.NotesFeatureTest do
  use Cabbage.Feature, file: "notes.feature", async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import ShelfWeb.LiveHelpers, only: [page: 1]
  import ShelfWeb.ShelfFixtures
  import_steps(ShelfWeb.HttpSteps)
  import_steps(ShelfWeb.LiveSteps)
  import_steps(ShelfWeb.NoteSteps)
  import ShelfWeb.NoteSteps, only: [annotations: 2]

  @endpoint ShelfWebWeb.Endpoint

  setup do
    {:ok, %{view: nil}}
  end

  defthen ~r/^the tab "(?<label>[^"]+)" is selected$/, %{label: label}, %{view: view} do
    selected =
      page(view) |> LazyHTML.query(~s([role=tab][aria-selected="true"])) |> LazyHTML.text()

    assert String.starts_with?(selected, label)
  end

  defgiven ~r/^shelf has the highlights of the day "(?<date>[^"]+)" with (?<n>\d+) highlights$/,
           %{date: date, n: n},
           _state do
    highlights =
      for i <- 1..String.to_integer(n)//1 do
        %{
          "id" => "H#{i}",
          "work" => "01J9Z3K0000000000000000001",
          "title" => "Kubernetes Patterns",
          "authors" => ["Bilgin Ibryam"],
          "file" => "01J9Z3K0000000000000000001~kp.epub",
          "locator" => "page=12",
          "place" => "page 12",
          "quote" => "Pods share a network",
          "color" => "blue",
          "note" => "**important**",
          "createdAt" => "2026-01-01T00:00:00Z"
        }
      end

    put_fixture("annotations.resurface", %{
      "result" => %{"date" => date, "highlights" => highlights}
    })

    :ok
  end
end
