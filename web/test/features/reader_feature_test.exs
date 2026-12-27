defmodule ShelfWeb.ReaderFeatureTest do
  use Cabbage.Feature, file: "reader.feature", async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import ShelfWeb.LiveHelpers, only: [page: 1]
  import ShelfWeb.ShelfFixtures
  import_steps(ShelfWeb.HttpSteps)
  import_steps(ShelfWeb.LiveSteps)
  import_steps(ShelfWeb.NoteSteps)
  import ShelfWeb.NoteSteps, only: [annotations: 2]

  @endpoint ShelfWebWeb.Endpoint

  setup do
    {:ok, %{view: nil}}
  end

  defp fixtures, do: System.fetch_env!("FAKE_SHELF_FIXTURES") |> File.read!() |> JSON.decode!()

  defp reader(view), do: page(view) |> LazyHTML.query("#reader")

  # -- the file

  defp update_work(id, fun) do
    works = fixtures()["works"]
    put_fixture("works", Map.put(works, id, fun.(works[id])))
  end

  defp file(work, name, format) do
    %{
      "id" => work <> "~" <> name,
      "name" => name,
      "format" => format,
      "sizeBytes" => 100,
      "pages" => nil,
      "progress" => nil,
      "role" => "book"
    }
  end

  defgiven ~r/^the work "(?<id>[^"]+)" has the file "(?<name>[^"]+)"$/,
           %{id: id, name: name},
           _state do
    update_work(
      id,
      &Map.put(&1, "files", [file(id, name, Path.extname(name) |> String.trim_leading("."))])
    )

    :ok
  end

  # The Gherkin parser drops the empty lines of a doc string: a line "(blank)" stands for one.
  defgiven ~r/^the work "(?<id>[^"]+)" has the article "(?<name>[^"]+)" with the text:$/,
           %{id: id, name: name, doc_string: text},
           _state do
    dir = tmp_dir("article")
    ShelfWeb.Http.with_library(dir)
    path = Path.join(dir, name)

    lines =
      text
      |> String.split("\n")
      |> Enum.map(&String.trim_leading/1)
      |> Enum.map(&if(&1 == "(blank)", do: "", else: &1))

    File.write!(path, Enum.join(lines, "\n"))
    update_work(id, &Map.put(&1, "files", [file(id, name, "md")]))

    put_fixture("files.resolve:" <> id <> "~" <> name, %{
      "result" => %{"path" => path, "name" => name, "contentType" => "text/markdown"}
    })

    :ok
  end

  defthen ~r/^the reader shows the format "(?<format>[^"]+)" of the file "(?<file>[^"]+)"$/,
          %{format: format, file: file},
          %{view: view} do
    assert LazyHTML.attribute(reader(view), "data-format") == [format]
    assert LazyHTML.attribute(reader(view), "data-file") == [file]
  end

  defthen ~r/^the reader loads "(?<url>[^"]+)"$/, %{url: url}, %{view: view} do
    assert LazyHTML.attribute(reader(view), "data-url") == [url]
  end

  defthen ~r/^the reader starts at "(?<locator>[^"]+)"$/, %{locator: locator}, %{view: view} do
    assert LazyHTML.attribute(reader(view), "data-progress") == [locator]
  end

  defthen ~r/^the page is as wide as the window$/, _vars, %{view: view} do
    assert page(view) |> LazyHTML.query("main > div.max-w-none") |> Enum.count() == 1
    :ok
  end

  # -- the article

  defp article(view), do: page(view) |> LazyHTML.query("article")

  defthen ~r/^the article has the heading "(?<text>[^"]+)"$/, %{text: text}, %{view: view} do
    assert article(view) |> LazyHTML.query("h1") |> LazyHTML.text() |> String.trim() == text
  end

  defthen ~r/^the article shows "(?<text>[^"]+)" in bold$/, %{text: text}, %{view: view} do
    assert article(view) |> LazyHTML.query("strong") |> LazyHTML.text() |> String.trim() == text
  end

  defthen ~r/^the article shows the image "(?<src>[^"]+)"$/, %{src: src}, %{view: view} do
    assert article(view) |> LazyHTML.query("img") |> LazyHTML.attribute("src") == [src]
  end

  defthen ~r/^the article has no image from "(?<host>[^"]+)"$/, %{host: host}, %{view: view} do
    refute article(view) |> LazyHTML.to_html() =~ host
  end

  defthen ~r/^the article has no script$/, _vars, %{view: view} do
    assert article(view) |> LazyHTML.query("script") |> LazyHTML.to_tree() == []
  end

  defthen ~r/^the article shows "(?<text>[^"]+)" as "(?<element>[^"]+)"$/,
          %{text: text, element: element},
          %{view: view} do
    assert article(view)
           |> LazyHTML.query(element)
           |> Enum.any?(&(&1 |> LazyHTML.text() |> String.trim() == text))

    :ok
  end

  # The stylesheet is not built for the tests: the class and the source of its rules are checked.
  defthen ~r/^the article is set with the typography for long texts$/, _vars, %{view: view} do
    assert "prose" in article_classes(view)
    assert stylesheet() =~ ~s(@plugin "@tailwindcss/typography")
    :ok
  end

  defthen ~r/^the lines of the article are limited to the reading width$/, _vars, %{view: view} do
    assert "article" in article_classes(view)
    assert stylesheet() =~ ~r/\.article > \* \{[^}]*max-width: var\(--measure\)/
    :ok
  end

  defthen ~r/^the article has (?<count>\d+) wide "(?<element>[^"]+)"$/,
          %{count: count, element: element},
          %{view: view} do
    assert article(view) |> LazyHTML.query(element) |> Enum.count() == String.to_integer(count)
    :ok
  end

  defp article_classes(view),
    do: article(view) |> LazyHTML.attribute("class") |> Enum.flat_map(&String.split/1)

  defp stylesheet, do: File.read!(Path.expand("../../assets/css/app.css", __DIR__))

  # -- the notes

  defthen ~r/^the note "(?<quote>[^"]+)" shows "(?<text>[^"]+)" in bold$/,
          %{quote: quote_, text: text},
          %{view: view} do
    items =
      page(view)
      |> LazyHTML.query(~s(ul[aria-label="Notes"] > li))
      |> LazyHTML.to_tree()
      |> Enum.filter(&(LazyHTML.from_tree([&1]) |> LazyHTML.text() =~ quote_))

    assert [item] = items
    assert [item] |> LazyHTML.from_tree() |> LazyHTML.query("strong") |> LazyHTML.text() == text
  end

  defthen ~r/^the notes of the reader hold (?<n>\d+) annotations$/, %{n: n}, %{view: view} do
    [json] = reader(view) |> LazyHTML.attribute("data-annotations")
    assert length(JSON.decode!(json)) == String.to_integer(n)
  end

  defwhen ~r/^I write the new note "(?<text>[^"]+)"$/, %{text: text}, %{view: view} do
    view |> form("#note-add-form", %{"note" => text}) |> render_submit()
    :ok
  end

  defwhen ~r/^I click the place of the note "(?<quote>[^"]+)"$/, %{quote: quote_}, %{view: view} do
    view
    |> element(~s(button[phx-click="note_go"]), quote_)
    |> render_click()

    :ok
  end

  # -- what the script reports

  defwhen ~r/^the script reports a highlight of "(?<quote>[^"]+)" at "(?<locator>[^"]+)" in "(?<color>[^"]+)"$/,
          %{quote: quote_, locator: locator, color: color},
          %{view: view} do
    render_hook(view, "annotate", %{
      "kind" => "highlight",
      "locator" => locator,
      "quote" => %{"exact" => quote_, "prefix" => "", "suffix" => ""},
      "color" => color
    })

    :ok
  end

  defwhen ~r/^the script reports a bookmark at "(?<locator>[^"]+)"$/, %{locator: locator}, %{
    view: view
  } do
    render_hook(view, "bookmark", %{"locator" => locator})
    :ok
  end

  defwhen ~r/^the script reports the place "(?<locator>[^"]+)"$/, %{locator: locator}, %{
    view: view
  } do
    render_hook(view, "progress", %{"locator" => locator})
    :ok
  end

  defwhen ~r/^the script asks to quote "(?<passage>[^"]+)" at "(?<locator>[^"]+)"$/,
          %{passage: passage, locator: locator},
          %{view: view} do
    render_hook(view, "quote", %{"passage" => passage, "locator" => locator})
    :ok
  end

  defgiven ~r/^shelf keeps the place "(?<locator>[^"]+)" of the file "(?<file>[^"]+)"$/,
           %{locator: locator, file: file},
           _state do
    put_fixture("files.progress", %{
      "cases" => [
        %{
          "when" => %{"id" => file, "locator" => locator},
          "result" => %{"locator" => locator, "updatedAt" => "2026-02-01T00:00:00Z"}
        }
      ]
    })

    :ok
  end

  defgiven ~r/^shelf quotes "(?<passage>[^"]+)" of the file "(?<file>[^"]+)" as "(?<text>[^"]+)"$/,
           %{passage: passage, file: file, text: text},
           _state do
    put_fixture("files.quote", %{
      "cases" => [
        %{
          "when" => %{"id" => file, "quote" => passage},
          "result" => %{
            "id" => file,
            "citeKey" => "ibryam2019",
            "place" => nil,
            "text" => String.replace(text, "\\n", "\n"),
            "bibtex" => "@book{ibryam2019}"
          }
        }
      ]
    })

    :ok
  end

  defthen ~r/^the reader has kept the place "(?<locator>[^"]+)"$/, %{locator: locator}, %{
    view: view
  } do
    assert page(view) |> LazyHTML.query("#reader-state") |> LazyHTML.attribute("data-saved") ==
             [locator]
  end

  defthen ~r/^the reader has not kept the place "(?<locator>[^"]+)"$/,
          %{locator: locator},
          %{view: view} do
    refute page(view) |> LazyHTML.query("#reader-state") |> LazyHTML.attribute("data-saved") ==
             [locator]
  end

  defthen ~r/^the script is told the quote "(?<text>[^"]+)"$/, %{text: text}, %{view: view} do
    expected = String.replace(text, "\\n", "\n")
    assert_push_event(view, "quote", %{text: ^expected})
  end

  defthen ~r/^the script is told the quote error "(?<text>[^"]+)"$/, %{text: text}, %{view: view} do
    assert_push_event(view, "quote", %{error: ^text})
  end

  defthen ~r/^the script is told to go to "(?<locator>[^"]+)"$/, %{locator: locator}, %{
    view: view
  } do
    assert_push_event(view, "go", %{locator: ^locator})
  end
end
