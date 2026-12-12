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

  defgiven ~r/^the library has the tags "(?<tags>[^"]*)"$/, %{tags: tags}, _state do
    paths = split_list(tags)

    node = fn node, path ->
      %{
        "name" => path |> String.split("/") |> List.last(),
        "path" => path,
        "works" => 1,
        "direct" => 1,
        "children" => for(p <- paths, parent(p) == path, do: node.(node, p))
      }
    end

    put_fixture("tags.list", %{
      "result" => %{
        "tags" => length(paths),
        "roots" => for(p <- paths, parent(p) not in paths, do: node.(node, p))
      }
    })

    :ok
  end

  defthen ~r/^the field "(?<label>[^"]+)" offers the tags "(?<tags>[^"]*)"$/,
          %{label: label, tags: tags},
          %{view: view} do
    html = page(view)

    [list] =
      html |> LazyHTML.query(~s(input[aria-label="#{label}"])) |> LazyHTML.attribute("list")

    offered =
      html
      |> LazyHTML.query(~s(datalist##{list} option))
      |> LazyHTML.attribute("value")

    assert offered == split_list(tags)
    :ok
  end

  defp split_list(text),
    do:
      text
      |> String.split(",", trim: true)
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))

  defp parent(path) do
    case String.split(path, "/") do
      [_] -> nil
      parts -> parts |> Enum.drop(-1) |> Enum.join("/")
    end
  end

  defwhen ~r/^I add the tag "(?<tag>[^"]*)"$/, %{tag: tag}, %{view: view} do
    view |> form("#tag-form", %{"tag" => tag}) |> render_submit()
    :ok
  end

  # The browser notices the pick (hook TagPick in app.js) and sends what the hook sends here.
  defwhen ~r/^I pick the tag "(?<tag>[^"]*)" from the list of the field "(?<label>[^"]+)"$/,
          %{tag: tag, label: label},
          %{view: view} do
    view
    |> element(~s|form[phx-hook="TagPick"]:has(input[aria-label="#{label}"])|)
    |> render_hook("suggest_tag", %{"tag" => tag})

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
end
