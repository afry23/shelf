defmodule ShelfWeb.WorkManageFeatureTest do
  use Cabbage.Feature, file: "work-manage.feature", async: false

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

  defgiven ~r/^the library lists the sample books$/, _vars, _state do
    put_fixture("works.browse", %{"dataset" => sample_books()})
    :ok
  end

  defgiven ~r/^the works "(?<a>[^"]+)" and "(?<b>[^"]+)" are linked$/, %{a: a, b: b}, _state do
    {:ok, _} = ShelfWeb.Rpc.call("works.link", %{"id" => a, "other" => b})
    :ok
  end

  defgiven ~r/^shelf finds the similar book "(?<title>[^"]+)" for the work "(?<id>[^"]+)"$/,
           %{title: title, id: id},
           _state do
    book = Enum.find(sample_books(), &(&1["title"] == title))

    item = %{
      "id" => book["id"],
      "title" => title,
      "authors" => book["authors"],
      "year" => book["year"],
      "language" => "en",
      "formats" => book["formats"],
      "score" => 0.9,
      "passages" => []
    }

    put_fixture("works.similar:" <> id, %{
      "result" => %{"id" => id, "title" => "x", "total" => 1, "note" => nil, "results" => [item]}
    })

    :ok
  end

  defgiven ~r/^shelf exports the work "(?<id>[^"]+)" as "(?<name>[^"]+)" with the text "(?<text>[^"]*)"$/,
           %{id: id, name: name, text: text},
           _state do
    put_fixture("works.export:" <> id, %{"result" => %{"fileName" => name, "content" => text}})
    :ok
  end

  defgiven ~r/^shelf cites the work "(?<id>[^"]+)" in "(?<format>[^"]+)" as "(?<name>[^"]+)" with the text "(?<text>[^"]*)"$/,
           %{id: id, format: format, name: name, text: text},
           _state do
    put_fixture("works.citation:" <> id, %{
      "result" => %{
        "fileName" => name,
        "format" => format,
        "content" => text,
        "works" => 1,
        "skipped" => []
      }
    })

    :ok
  end

  defwhen ~r/^I search a work to link for "(?<q>[^"]*)"$/, %{q: q}, %{view: view} do
    view |> form("#link-search", %{"query" => q}) |> render_change()
    :ok
  end

  defwhen ~r/^I choose the work "(?<title>[^"]+)" to link$/, %{title: title}, %{view: view} do
    view |> element(~s(button[aria-label="Choose #{title}"])) |> render_click()
    :ok
  end

  defwhen ~r/^I link it with the note "(?<note>[^"]*)"$/, %{note: note}, %{view: view} do
    view |> form("#link-form", %{"note" => note}) |> render_submit()
    :ok
  end

  defwhen ~r/^I change the note of the link "(?<title>[^"]+)" to "(?<note>[^"]*)"$/,
          %{title: title, note: note},
          %{view: view} do
    view |> form("#note-" <> id_of(title), %{"note" => note}) |> render_submit()
    :ok
  end

  defwhen ~r/^I search a work to merge in for "(?<q>[^"]*)"$/, %{q: q}, %{view: view} do
    view |> form("#merge-search", %{"query" => q}) |> render_change()
    :ok
  end

  defthen ~r/^the note of the link "(?<title>[^"]+)" is "(?<note>[^"]*)"$/,
          %{title: title, note: note},
          %{view: view} do
    assert page(view)
           |> LazyHTML.query("#note-#{id_of(title)} input[name=note]")
           |> LazyHTML.attribute("value") == [note]
  end

  defthen ~r/^I am sent to "(?<path>[^"]+)"$/, %{path: path}, %{view: view} do
    assert_redirect(view, path)
  end

  defp id_of(title), do: Enum.find(sample_books(), &(&1["title"] == title))["id"]
end
