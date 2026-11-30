defmodule ShelfWeb.LiveSteps do
  @moduledoc """
  Steps for the features that drive a LiveView. The module that imports them must import `Phoenix.ConnTest` and
  `Phoenix.LiveViewTest` and set `@endpoint`.
  """
  use Cabbage.Feature

  defgiven ~r/^a library of three sample books$/, _vars, _state do
    ShelfWeb.ShelfFixtures.start_library(ShelfWeb.ShelfFixtures.sample_books())
    :ok
  end

  defgiven ~r/^a library of (?<n>\d+) filler books$/, %{n: n}, _state do
    ShelfWeb.ShelfFixtures.start_library(
      ShelfWeb.ShelfFixtures.filler_books(String.to_integer(n))
    )

    :ok
  end

  defgiven ~r/^an empty library$/, _vars, _state do
    ShelfWeb.ShelfFixtures.start_library([])
    :ok
  end

  defgiven ~r/^a pool of rpc processes that cannot start$/, _vars, _state do
    ShelfWeb.ShelfFixtures.use_fixtures(ShelfWeb.ShelfFixtures.tmp_dir("down"))
    ShelfWeb.ShelfFixtures.start_pool(binary: "/no/such/shelf")
    :ok
  end

  defgiven ~r/^shelf answers "(?<method>[^"]+)" with (?<json>\{.*\})$/,
           %{method: method, json: json},
           _state do
    ShelfWeb.ShelfFixtures.put_fixture(method, %{"result" => JSON.decode!(json)})
    :ok
  end

  defgiven ~r/^shelf answers "(?<method>[^"]+)" with the error "(?<kind>[^"]+)" and the message "(?<message>[^"]+)"$/,
           %{method: method, kind: kind, message: message},
           _state do
    ShelfWeb.ShelfFixtures.put_fixture(method, %{
      "error" => %{"kind" => kind, "message" => message}
    })

    :ok
  end

  defgiven ~r/^I opened "(?<path>[^"]+)"$/, %{path: path}, _state do
    {:ok, view, _html} = live(build_conn(), path)
    {:ok, %{view: view}}
  end

  defwhen ~r/^I open "(?<path>[^"]+)"$/, %{path: path}, _state do
    {:ok, view, _html} = live(build_conn(), path)
    {:ok, %{view: view}}
  end

  defwhen ~r/^I click the "(?<label>[^"]+)" button$/, %{label: label}, %{view: view} do
    view |> element(ShelfWeb.LiveHelpers.button(label)) |> render_click()
    :ok
  end

  defthen ~r/^the heading "(?<title>[^"]+)" is shown$/, %{title: title}, %{view: view} do
    assert ShelfWeb.LiveHelpers.page(view) |> LazyHTML.query("h1") |> LazyHTML.text() == title
  end

  defthen ~r/^the page shows the text "(?<text>[^"]+)"$/, %{text: text}, %{view: view} do
    assert ShelfWeb.LiveHelpers.text(view) =~ text
  end

  defthen ~r/^the page does not show the text "(?<text>[^"]+)"$/, %{text: text}, %{view: view} do
    refute ShelfWeb.LiveHelpers.text(view) =~ text
  end

  defthen ~r/^the list "(?<list>[^"]+)" has (?<n>\d+) items$/, %{list: list, n: n}, %{view: view} do
    assert length(ShelfWeb.LiveHelpers.items(view, list)) == String.to_integer(n)
  end

  defthen ~r/^the first item of the list "(?<list>[^"]+)" is "(?<title>[^"]+)"$/,
          %{list: list, title: title},
          %{view: view} do
    assert [first | _] = ShelfWeb.LiveHelpers.items(view, list)
    assert first == title
  end

  defthen ~r/^the link "(?<title>[^"]+)" goes to "(?<href>[^"]+)"$/,
          %{title: title, href: href},
          %{view: view} do
    links =
      ShelfWeb.LiveHelpers.page(view)
      |> LazyHTML.query(~s(a[aria-label="#{title}"]))
      |> LazyHTML.attribute("href")

    assert links == [href]
  end

  defthen ~r/^the "(?<label>[^"]+)" button is (?<state>pressed|not pressed|shown|not shown|current|disabled)$/,
          %{label: label, state: state},
          %{view: view} do
    base = ShelfWeb.LiveHelpers.button(label)

    case state do
      "pressed" -> assert has_element?(view, base <> ~s([aria-pressed="true"]))
      "not pressed" -> assert has_element?(view, base <> ~s([aria-pressed="false"]))
      "current" -> assert has_element?(view, base <> ~s([aria-current="page"]))
      "shown" -> assert has_element?(view, base)
      "not shown" -> refute has_element?(view, base)
      "disabled" -> assert has_element?(view, base <> "[disabled]")
    end
  end

  defthen ~r/^an alert says "(?<text>[^"]+)"$/, %{text: text}, %{view: view} do
    assert ShelfWeb.LiveHelpers.page(view) |> LazyHTML.query("[role=alert]") |> LazyHTML.text() =~
             text
  end

  defthen ~r/^the browser address contains "(?<part>[^"]+)"$/, %{part: part}, %{view: view} do
    assert_patch(view) =~ part
  end

  defthen ~r/^the browser is told to store "(?<key>[^"]+)" as "(?<value>[^"]+)"$/,
          %{key: key, value: value},
          %{view: view} do
    assert_push_event(view, "store", %{key: ^key, value: ^value})
  end

  defthen ~r/^the page has a search field that sends to "(?<path>[^"]+)"$/, %{path: path}, %{
    view: view
  } do
    assert has_element?(view, ~s(form[action="#{path}"] input[name="q"]))
  end

  defgiven ~r/^the sample works$/, _vars, _state do
    ShelfWeb.ShelfFixtures.use_fixtures(ShelfWeb.ShelfFixtures.tmp_dir("works"))
    ShelfWeb.ShelfFixtures.put_fixture("works", ShelfWeb.ShelfFixtures.sample_works())
    ShelfWeb.ShelfFixtures.start_pool([])
    :ok
  end

  defwhen ~r/^I click the "(?<label>[^"]+)" tab$/, %{label: label}, %{view: view} do
    view |> element(~s([role=tab]), ~r/^#{label}/) |> render_click()
    :ok
  end

  defthen ~r/^the tabs are "(?<labels>[^"]+)"$/, %{labels: labels}, %{view: view} do
    shown =
      ShelfWeb.LiveHelpers.page(view)
      |> LazyHTML.query("[role=tab]")
      |> LazyHTML.to_tree()
      |> Enum.map(fn node ->
        [node] |> LazyHTML.from_tree() |> LazyHTML.text() |> String.trim()
      end)

    assert Enum.join(shown, ", ") == labels
  end

  defgiven ~r/^the library lists the sample books$/, _vars, _state do
    ShelfWeb.ShelfFixtures.put_fixture("works.browse", %{
      "dataset" => ShelfWeb.ShelfFixtures.sample_books()
    })

    :ok
  end

  defthen ~r/^I am sent to "(?<path>[^"]+)"$/, %{path: path}, %{view: view} do
    assert_redirect(view, path)
  end
end
