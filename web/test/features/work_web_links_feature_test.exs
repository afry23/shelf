defmodule ShelfWeb.WorkWebLinksFeatureTest do
  use Cabbage.Feature, file: "work-web-links.feature", async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import ShelfWeb.LiveHelpers, only: [page: 1, items: 2]
  import_steps(ShelfWeb.HttpSteps)
  import_steps(ShelfWeb.LiveSteps)

  @endpoint ShelfWebWeb.Endpoint

  setup do
    {:ok, %{view: nil}}
  end

  defgiven ~r/^the work "(?<id>[^"]+)" has the web link "(?<url>[^"]+)" with the note "(?<note>[^"]*)"$/,
           %{id: id, url: url, note: note},
           _state do
    {:ok, _} = ShelfWeb.Rpc.call("works.link", %{"id" => id, "url" => url, "note" => note})
    :ok
  end

  defwhen ~r/^I add the web link "(?<url>[^"]+)" with the note "(?<note>[^"]*)"$/,
          %{url: url, note: note},
          %{view: view} do
    view |> form("#web-link-form", %{"url" => url, "note" => note}) |> render_submit()
    :ok
  end

  defwhen ~r/^I change the note of the web link "(?<url>[^"]+)" to "(?<note>[^"]*)"$/,
          %{url: url, note: note},
          %{view: view} do
    view |> form("#web-note-#{index_of(view, url)}", %{"note" => note}) |> render_submit()
    :ok
  end

  defthen ~r/^the note of the web link "(?<url>[^"]+)" is "(?<note>[^"]*)"$/,
          %{url: url, note: note},
          %{view: view} do
    value =
      page(view)
      |> LazyHTML.query("#web-note-#{index_of(view, url)} input[name=note]")
      |> LazyHTML.attribute("value")

    # An input without a value has no attribute at all.
    assert (List.first(value) || "") == note
    :ok
  end

  defthen ~r/^the link "(?<title>[^"]+)" opens in a new tab$/, %{title: title}, %{view: view} do
    link = page(view) |> LazyHTML.query(~s(a[aria-label="#{title}"]))
    assert LazyHTML.attribute(link, "target") == ["_blank"]
    assert [rel] = LazyHTML.attribute(link, "rel")
    assert rel =~ "noopener"
    :ok
  end

  defp index_of(view, url), do: Enum.find_index(items(view, "Web links"), &(&1 == url))
end
