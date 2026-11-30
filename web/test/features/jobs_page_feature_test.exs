defmodule ShelfWeb.JobsPageFeatureTest do
  use Cabbage.Feature, file: "jobs-page.feature", async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import ShelfWeb.JobHelpers
  import ShelfWeb.LiveHelpers, only: [page: 1, text: 1]
  import_steps(ShelfWeb.HttpSteps)
  import_steps(ShelfWeb.LiveSteps)
  import_steps(ShelfWeb.JobSteps)

  @endpoint ShelfWebWeb.Endpoint

  setup do
    {:ok, %{view: nil}}
  end

  defwhen ~r/^I start the job "(?<kind>[^"]+)"$/, %{kind: kind}, _state do
    {:ok, _id} = ShelfWeb.Jobs.start(String.to_atom(kind))
    :ok
  end

  defwhen ~r/^I cancel the running jobs$/, _vars, _state do
    for %{id: id, status: :running} <- ShelfWeb.Jobs.list(), do: ShelfWeb.Jobs.cancel(id)
    :ok
  end

  # The page changes when the event of the job reaches the LiveView, a moment after the job changed.
  defthen ~r/^soon the page shows the text "(?<text>[^"]+)"$/, %{text: text}, %{view: view} do
    eventually(fn -> text(view) =~ text end)
    :ok
  end

  defthen ~r/^soon the page does not show the text "(?<text>[^"]+)"$/, %{text: text}, %{
    view: view
  } do
    eventually(fn -> not (text(view) =~ text) end)
    :ok
  end

  defthen ~r/^soon the page lists (?<n>\d+) jobs$/, %{n: n}, %{view: view} do
    n = String.to_integer(n)
    eventually(fn -> length(items(view)) == n end)
    :ok
  end

  defthen ~r/^the first job is "(?<label>[^"]+)"$/, %{label: label}, %{view: view} do
    assert [first | _] = items(view)
    assert first == label
  end

  defthen ~r/^the progress bar "(?<label>[^"]+)" is at (?<done>\d+) of (?<total>\d+)$/,
          %{label: label, done: done, total: total},
          %{view: view} do
    bar = page(view) |> LazyHTML.query(~s(progress[aria-label="#{label}"]))
    assert LazyHTML.attribute(bar, "value") == [done]
    assert LazyHTML.attribute(bar, "max") == [total]
  end

  defp items(view) do
    page(view)
    |> LazyHTML.query(~s(ul[aria-label="Jobs"] > li h2))
    |> LazyHTML.to_tree()
    |> Enum.map(&(LazyHTML.from_tree([&1]) |> LazyHTML.text() |> String.trim()))
  end
end
