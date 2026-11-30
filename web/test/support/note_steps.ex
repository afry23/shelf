defmodule ShelfWeb.NoteSteps do
  @moduledoc "Steps about highlights, notes and bookmarks. The module that imports them imports `ShelfWeb.ShelfFixtures` and the Phoenix test helpers."
  use Cabbage.Feature

  import ShelfWeb.ShelfFixtures

  def annotations(file, extra) do
    list =
      (System.fetch_env!("FAKE_SHELF_FIXTURES") |> File.read!() |> JSON.decode!())["annotations"] ||
        []

    base = %{
      "id" => "A#{length(list) + 1}",
      "file" => file,
      "kind" => "note",
      "locator" => nil,
      "quote" => nil,
      "color" => nil,
      "note" => nil,
      "rects" => nil,
      "createdAt" => "2026-01-01T00:00:00Z",
      "updatedAt" => "2026-01-01T00:00:00Z"
    }

    put_fixture("annotations", list ++ [Map.merge(base, extra)])
    :ok
  end

  defgiven ~r/^the file "(?<file>[^"]+)" has no notes$/, %{file: _file}, _state do
    put_fixture("annotations", [])
    :ok
  end

  defgiven ~r/^the file "(?<file>[^"]+)" has the highlight "(?<quote>[^"]+)" at "(?<locator>[^"]+)" in "(?<color>[^"]+)" with the note "(?<note>[^"]*)"$/,
           %{file: file, quote: quote_, locator: locator, color: color, note: note},
           _state do
    annotations(file, %{
      "kind" => "highlight",
      "locator" => locator,
      "quote" => %{"exact" => quote_, "prefix" => nil, "suffix" => nil},
      "color" => color,
      "note" => note
    })
  end

  defgiven ~r/^the file "(?<file>[^"]+)" has a bookmark at "(?<locator>[^"]+)"$/,
           %{file: file, locator: locator},
           _state do
    annotations(file, %{"kind" => "bookmark", "locator" => locator})
  end

  defgiven ~r/^the file "(?<file>[^"]+)" has the note "(?<note>[^"]+)"$/,
           %{file: file, note: note},
           _state do
    annotations(file, %{"kind" => "note", "note" => note})
  end

  defwhen ~r/^I save the note "(?<text>[^"]*)"$/, %{text: text}, %{view: view} do
    view |> form("#note-form", %{"note" => text}) |> render_submit()
    :ok
  end
end
