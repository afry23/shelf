defmodule ShelfWeb.WorkFeatureTest do
  use Cabbage.Feature, file: "work.feature", async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import ShelfWeb.LiveHelpers, only: [page: 1]
  import ShelfWeb.ShelfFixtures
  import_steps(ShelfWeb.HttpSteps)
  import_steps(ShelfWeb.LiveSteps)

  @endpoint ShelfWebWeb.Endpoint

  @names %{
    "Title" => "title",
    "Subtitle" => "subtitle",
    "Language" => "language",
    "Year" => "year",
    "Publisher" => "publisher",
    "Edition" => "edition",
    "Cite key" => "citeKey",
    "Series" => "series",
    "Series number" => "seriesIndex",
    "ISBN" => "isbn",
    "Authors (one to a line)" => "authors",
    "Description" => "description"
  }

  setup do
    {:ok, %{view: nil}}
  end

  defgiven ~r/^the sample works$/, _vars, _state do
    use_fixtures(tmp_dir("works"))
    put_fixture("works", sample_works())
    start_pool([])
    :ok
  end

  defgiven ~r/^shelf suggests the tag "(?<tag>[^"]+)" for the work "(?<id>[^"]+)"$/,
           %{tag: tag, id: id},
           _state do
    put_fixture("works.tagSuggestions:" <> id, %{
      "result" => %{
        "id" => id,
        "title" => "x",
        "total" => 1,
        "note" => nil,
        "suggestions" => [%{"tag" => tag, "works" => 3, "score" => 0.5}]
      }
    })

    :ok
  end

  defgiven ~r/^shelf suggests the cite key "(?<key>[^"]+)" for the work "(?<id>[^"]+)"$/,
           %{key: key, id: id},
           _state do
    put_fixture("works.citeKeySuggest:" <> id, %{"result" => %{"citeKey" => key}})
    :ok
  end

  defwhen ~r/^I add the tag "(?<tag>[^"]*)"$/, %{tag: tag}, %{view: view} do
    view |> form("#tag-form", %{"tag" => tag}) |> render_submit()
    :ok
  end

  defwhen ~r/^I fill the "(?<label>[^"]+)" field with "(?<value>[^"]*)"$/,
          %{label: label, value: value},
          %{view: view} do
    view
    |> form("#edit-form", %{@names[label] => String.replace(value, "\\n", "\n")})
    |> render_change()

    :ok
  end

  defwhen ~r/^I save the details$/, _vars, %{view: view} do
    view |> form("#edit-form") |> render_submit()
    :ok
  end

  defwhen ~r/^I click the "(?<label>[^"]+)" tab$/, %{label: label}, %{view: view} do
    view |> element(~s([role=tab]), ~r/^#{label}/) |> render_click()
    :ok
  end

  defthen ~r/^the heading "(?<title>[^"]+)" is shown$/, %{title: title}, %{view: view} do
    assert page(view) |> LazyHTML.query("h1") |> LazyHTML.text() == title
  end

  defthen ~r/^the cover of the work shows "(?<src>[^"]+)"$/, %{src: src}, %{view: view} do
    assert has_element?(view, ~s(aside img[src="#{src}"]))
  end

  defthen ~r/^the "(?<label>[^"]+)" field has the value "(?<value>[^"]*)"$/,
          %{label: label, value: value},
          %{view: view} do
    name = @names[label]
    html = page(view)

    inputs =
      LazyHTML.query(html, ~s(#edit-form input[name="#{name}"])) |> LazyHTML.attribute("value")

    areas = LazyHTML.query(html, ~s(#edit-form textarea[name="#{name}"])) |> LazyHTML.text()
    assert (inputs ++ [areas]) |> Enum.reject(&(&1 == "")) |> List.first("") == value
  end

  defthen ~r/^the tab "(?<label>[^"]+)" is selected$/, %{label: label}, %{view: view} do
    selected =
      page(view) |> LazyHTML.query(~s([role=tab][aria-selected="true"])) |> LazyHTML.text()

    assert String.starts_with?(selected, label)
  end

  defthen ~r/^the tabs are "(?<labels>[^"]+)"$/, %{labels: labels}, %{view: view} do
    shown =
      page(view)
      |> LazyHTML.query("[role=tab]")
      |> LazyHTML.to_tree()
      |> Enum.map(fn node ->
        [node] |> LazyHTML.from_tree() |> LazyHTML.text() |> String.trim()
      end)

    assert Enum.join(shown, ", ") == labels
  end
end
