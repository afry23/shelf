defmodule ShelfWeb.LibraryFeatureTest do
  use Cabbage.Feature, file: "library.feature", async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import ShelfWeb.LiveHelpers, only: [page: 1]
  import_steps(ShelfWeb.HttpSteps)
  import_steps(ShelfWeb.LiveSteps)

  @endpoint ShelfWebWeb.Endpoint

  setup do
    {:ok, %{view: nil}}
  end

  defgiven ~r/^the config sets the page size (?<n>\d+)$/, %{n: n}, _state do
    ShelfWeb.Http.with_settings(&put_in(&1.ui.page_size, String.to_integer(n)))
    :ok
  end

  defgiven ~r/^the config sets the page sizes (?<sizes>[\d, ]+) with the page size (?<n>\d+)$/,
           %{sizes: sizes, n: n},
           _state do
    sizes = sizes |> String.split(",") |> Enum.map(&(&1 |> String.trim() |> String.to_integer()))

    ShelfWeb.Http.with_settings(
      &(&1
        |> put_in([:ui, :page_sizes], sizes)
        |> put_in([:ui, :page_size], String.to_integer(n)))
    )

    :ok
  end

  defwhen ~r/^I choose "(?<option>[^"]+)" in the "(?<list>[^"]+)" list$/,
          %{option: option, list: list},
          %{view: view} do
    {form, field, value} =
      case list do
        "Sort by" ->
          {"#sort-form", "sort",
           %{
             "Title" => "title",
             "Author" => "author",
             "Year" => "year",
             "Date added" => "added",
             "Last changed" => "updated"
           }[option]}

        "Works per page" ->
          {"#size-form", "limit", option}
      end

    view |> form(form, %{field => value}) |> render_change()
    :ok
  end

  defwhen ~r/^the browser reports the stored view "(?<view>[^"]+)"$/, %{view: value}, %{
    view: view
  } do
    render_hook(view, "prefs", %{"view" => value, "limit" => nil})
    :ok
  end

  defwhen ~r/^the browser reports the stored page size "(?<n>\d+)"$/, %{n: n}, %{view: view} do
    render_hook(view, "prefs", %{"view" => nil, "limit" => n})
    :ok
  end

  defthen ~r/^the book "(?<title>[^"]+)" shows its cover$/, %{title: title}, %{view: view} do
    assert page(view)
           |> LazyHTML.query(~s(a[aria-label="#{title}"] img[src$="/cover"]))
           |> Enum.count() == 1
  end

  defthen ~r/^the book "(?<title>[^"]+)" shows a spine instead of a cover$/, %{title: title}, %{
    view: view
  } do
    assert page(view) |> LazyHTML.query(~s(a[aria-label="#{title}"] [data-spine])) |> Enum.count() ==
             1

    assert page(view) |> LazyHTML.query(~s(a[aria-label="#{title}"] img)) |> Enum.count() == 0
  end

  defthen ~r/^the book "(?<title>[^"]+)" shows its (?:author|year) "(?<text>[^"]+)"$/,
          %{title: title, text: text},
          %{view: view} do
    assert page(view) |> LazyHTML.query(~s(a[aria-label="#{title}"])) |> LazyHTML.text() =~ text
  end

  defthen ~r/^the row "(?<title>[^"]+)" of the list "Books" shows "(?<text>[^"]+)"$/,
          %{title: title, text: text},
          %{view: view} do
    assert page(view)
           |> LazyHTML.query(~s(ul[aria-label="Books"] a[aria-label="#{title}"]))
           |> LazyHTML.text() =~ text
  end

  defthen ~r/^the "Works per page" field has the value "(?<value>[^"]+)"$/, %{value: value}, %{
    view: view
  } do
    assert page(view)
           |> LazyHTML.query("#page-size option[selected]")
           |> LazyHTML.attribute("value") == [value]
  end

  defthen ~r/^the "Works per page" list offers "(?<values>[^"]+)"$/, %{values: values}, %{
    view: view
  } do
    offered = page(view) |> LazyHTML.query("#page-size option") |> LazyHTML.attribute("value")
    assert Enum.join(offered, ", ") == values
  end
end
