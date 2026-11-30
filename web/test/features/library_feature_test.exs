defmodule ShelfWeb.LibraryFeatureTest do
  use Cabbage.Feature, file: "library.feature", async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import ShelfWeb.ShelfFixtures
  import_steps(ShelfWeb.HttpSteps)

  @endpoint ShelfWebWeb.Endpoint

  setup do
    {:ok, %{view: nil}}
  end

  # -- the library

  defgiven ~r/^a library of three sample books$/, _vars, _state do
    start_library(sample_books())
    :ok
  end

  defgiven ~r/^a library of (?<n>\d+) filler books$/, %{n: n}, _state do
    start_library(filler_books(String.to_integer(n)))
    :ok
  end

  defgiven ~r/^an empty library$/, _vars, _state do
    start_library([])
    :ok
  end

  defgiven ~r/^a pool of rpc processes that cannot start$/, _vars, _state do
    use_fixtures(tmp_dir("down"))
    start_pool(binary: "/no/such/shelf")
    :ok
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

  # -- the browser

  defgiven ~r/^I opened "(?<path>[^"]+)"$/, %{path: path}, _state do
    {:ok, view, _html} = live(build_conn(), path)
    {:ok, %{view: view}}
  end

  defwhen ~r/^I open "(?<path>[^"]+)"$/, %{path: path}, _state do
    {:ok, view, _html} = live(build_conn(), path)
    {:ok, %{view: view}}
  end

  defwhen ~r/^I click the "(?<label>[^"]+)" button$/, %{label: label}, %{view: view} do
    view |> element(button(label)) |> render_click()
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

  # -- what the page shows

  defthen ~r/^the page shows the text "(?<text>[^"]+)"$/, %{text: text}, %{view: view} do
    assert page(view) |> LazyHTML.text() =~ text
  end

  defthen ~r/^the list "Books" has (?<n>\d+) items$/, %{n: n}, %{view: view} do
    assert length(items(view)) == String.to_integer(n)
  end

  defthen ~r/^the first item of the list "Books" is "(?<title>[^"]+)"$/, %{title: title}, %{
    view: view
  } do
    assert [first | _] = items(view)
    assert first == title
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

  defthen ~r/^the link "(?<title>[^"]+)" goes to "(?<href>[^"]+)"$/,
          %{title: title, href: href},
          %{view: view} do
    assert page(view)
           |> LazyHTML.query(~s(a[aria-label="#{title}"]))
           |> LazyHTML.attribute("href") == [href]
  end

  defthen ~r/^the "(?<label>[^"]+)" button is (?<state>pressed|not pressed|shown|current)$/,
          %{label: label, state: state},
          %{view: view} do
    selector =
      case state do
        "pressed" -> button(label) <> ~s([aria-pressed="true"])
        "not pressed" -> button(label) <> ~s([aria-pressed="false"])
        "current" -> button(label) <> ~s([aria-current="page"])
        "shown" -> button(label)
      end

    assert has_element?(view, selector)
  end

  defthen ~r/^an alert says "(?<text>[^"]+)"$/, %{text: text}, %{view: view} do
    assert page(view) |> LazyHTML.query("[role=alert]") |> LazyHTML.text() =~ text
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

  defthen ~r/^the browser address contains "(?<part>[^"]+)"$/, %{part: part}, %{view: view} do
    assert_patch(view) =~ part
  end

  defthen ~r/^the browser is told to store "(?<key>[^"]+)" as "(?<value>[^"]+)"$/,
          %{key: key, value: value},
          %{view: view} do
    assert_push_event(view, "store", %{key: ^key, value: ^value})
  end

  # -- helpers

  defp button(label), do: ~s(button[aria-label="#{label}"])
  defp page(view), do: view |> render() |> LazyHTML.from_fragment()

  defp items(view) do
    page(view)
    |> LazyHTML.query(~s(ul[aria-label="Books"] > li > a))
    |> LazyHTML.attribute("aria-label")
  end
end
