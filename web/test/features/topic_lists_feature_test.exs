defmodule ShelfWeb.TopicListsFeatureTest do
  use Cabbage.Feature, file: "topic-lists.feature", async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import ShelfWeb.ShelfFixtures
  import ShelfWeb.LiveHelpers, only: [page: 1]
  import_steps(ShelfWeb.HttpSteps)
  import_steps(ShelfWeb.LiveSteps)

  @endpoint ShelfWebWeb.Endpoint

  setup do
    {:ok, %{view: nil}}
  end

  defp box(label), do: ~s(input[type=checkbox][aria-label="#{label}"])

  defgiven ~r/^the topic list "(?<name>[^"]+)" with the works "(?<ids>[^"]*)"$/,
           %{name: name, ids: ids},
           _state do
    works = String.split(ids, ",", trim: true) |> Enum.map(&String.trim/1)
    put_fixture("lists", [%{"id" => "L1", "name" => name, "works" => works}])
    :ok
  end

  defwhen ~r/^I create the topic list "(?<name>[^"]+)"$/, %{name: name}, %{view: view} do
    view |> form("#new-list-form", %{"name" => name}) |> render_submit()
    :ok
  end

  defwhen ~r/^I rename the list to "(?<name>[^"]+)"$/, %{name: name}, %{view: view} do
    view |> form("#list-form", %{"name" => name}) |> render_submit()
    :ok
  end

  defwhen ~r/^I tick the box "(?<label>[^"]+)"$/, %{label: label}, %{view: view} do
    view |> element(box(label)) |> render_click()
    :ok
  end

  defthen ~r/^the box "(?<label>[^"]+)" is (?<state>ticked|not ticked)$/,
          %{label: label, state: state},
          %{view: view} do
    html = page(view)
    assert [_] = LazyHTML.query(html, box(label)) |> LazyHTML.to_tree()
    checked = LazyHTML.query(html, box(label) <> "[checked]") |> LazyHTML.to_tree()
    assert checked != [] == (state == "ticked")
  end

  defwhen ~r/^I create the list "(?<name>[^"]+)" from the page of the book$/,
          %{name: name},
          %{view: view} do
    view |> form("#work-new-list", %{"name" => name}) |> render_submit()
    :ok
  end

  defwhen ~r/^I add the selection to the list "(?<list>[^"]+)"$/, %{list: list}, %{view: view} do
    view |> form("#add-to-list", %{"list" => list}) |> render_submit()
    :ok
  end
end
