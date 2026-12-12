defmodule ShelfWeb.LibraryTagsFeatureTest do
  use Cabbage.Feature, file: "library-tags.feature", async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import ShelfWeb.ShelfFixtures
  import_steps(ShelfWeb.HttpSteps)
  import_steps(ShelfWeb.LiveSteps)
  import_steps(ShelfWeb.TagSteps)

  @endpoint ShelfWebWeb.Endpoint

  setup do
    {:ok, %{view: nil}}
  end

  defgiven ~r/^a library of the sample books and one without a tag$/, _vars, _state do
    start_library(sample_books() ++ filler_books(1))
    :ok
  end

  defwhen ~r/^the browser kept the open folders "(?<folders>[^"]+)"$/, %{folders: folders}, %{
    view: view
  } do
    view |> element("#library") |> render_hook("prefs", %{"openTags" => folders})
    :ok
  end

  defwhen ~r/^I rename the folder to "(?<name>[^"]+)"$/, %{name: name}, %{view: view} do
    view |> form("#tag-rename", %{"text" => name}) |> render_submit()
    :ok
  end

  defthen ~r/^the folder "(?<folder>[^"]+)" counts (?<count>\d+) books$/,
          %{folder: folder, count: count},
          %{view: view} do
    shown =
      ShelfWeb.LiveHelpers.page(view)
      |> LazyHTML.query(~s([data-tag-count="#{folder}"]))
      |> LazyHTML.text()
      |> String.trim()

    assert shown == count
  end
end
