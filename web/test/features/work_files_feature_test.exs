defmodule ShelfWeb.WorkFilesFeatureTest do
  use Cabbage.Feature, file: "work-files.feature", async: false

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

  defgiven ~r/^the work "(?<id>[^"]+)" has the extra file "(?<name>[^"]+)"$/,
           %{id: id, name: name},
           _state do
    path = System.fetch_env!("FAKE_SHELF_FIXTURES")
    fixtures = path |> File.read!() |> JSON.decode!()
    format = name |> Path.extname() |> String.trim_leading(".")

    file = %{
      "id" => id <> "~" <> name,
      "name" => name,
      "format" => format,
      "sizeBytes" => 5000,
      "pages" => nil,
      "progress" => nil,
      "role" => "book"
    }

    works = update_in(fixtures["works"][id]["files"], &(&1 ++ [file]))
    put_fixture("works", works["works"])
    :ok
  end

  defgiven ~r/^shelf knows online details for the work "(?<id>[^"]+)" that add the publisher "(?<publisher>[^"]+)"$/,
           %{id: id, publisher: publisher},
           _state do
    change = fn action, before, after_ ->
      %{"field" => "publisher", "action" => action, "before" => before, "after" => after_}
    end

    preview = fn changes ->
      %{
        "id" => id,
        "source" => "openlibrary",
        "match" => "isbn",
        "changes" => changes,
        "kept" => [],
        "candidates" => [],
        "warnings" => []
      }
    end

    put_fixture("works.enrich:" <> id, %{
      "cases" => [
        %{
          "when" => %{"overwrite" => true},
          "result" => preview.([change.("overwrite", publisher, "Overwritten Press")])
        },
        %{"when" => %{}, "result" => preview.([change.("add", nil, publisher)])}
      ]
    })

    put_fixture("works.enrichApply:" <> id, %{
      "result" => %{
        "id" => id,
        "source" => "openlibrary",
        "fields" => ["publisher"],
        "cover" => nil,
        "warnings" => []
      }
    })

    :ok
  end

  defgiven ~r/^shelf knows two online candidates for the work "(?<id>[^"]+)"$/,
           %{id: id},
           _state do
    candidates = [
      %{
        "number" => 1,
        "title" => "Kubernetes Patterns",
        "authors" => ["Bilgin Ibryam"],
        "publisher" => "O'Reilly",
        "year" => 2019,
        "isbn13" => nil
      },
      %{
        "number" => 2,
        "title" => "Kubernetes Patterns, 2nd ed",
        "authors" => ["Bilgin Ibryam"],
        "publisher" => "O'Reilly",
        "year" => 2023,
        "isbn13" => nil
      }
    ]

    base = %{"id" => id, "changes" => [], "kept" => [], "warnings" => []}

    put_fixture("works.enrich:" <> id, %{
      "cases" => [
        %{
          "when" => %{"pick" => 2},
          "result" =>
            Map.merge(base, %{"source" => "openlibrary", "match" => "pick", "candidates" => []})
        },
        %{"when" => %{}, "result" => Map.merge(base, %{"candidates" => candidates})}
      ]
    })

    :ok
  end

  defwhen ~r/^I search a work to move the file to for "(?<q>[^"]*)"$/, %{q: q}, %{view: view} do
    view |> form("#move-search", %{"query" => q}) |> render_change()
    :ok
  end

  defwhen ~r/^I choose the file "(?<name>[^"]+)" with the content "(?<content>[^"]*)"$/,
          %{name: name, content: content},
          %{view: view} do
    view
    |> file_input("#add-form", :file, [
      %{name: name, content: content, type: "application/octet-stream"}
    ])
    |> render_upload(name)

    :ok
  end

  defwhen ~r/^I let it replace "(?<name>[^"]+)"$/, %{name: name}, %{view: view} do
    value =
      page(view)
      |> LazyHTML.query("#add-form select[name=replace] option")
      |> LazyHTML.to_tree()
      |> Enum.find_value(fn {_, attrs, _} = node ->
        if [node] |> LazyHTML.from_tree() |> LazyHTML.text() |> String.trim() == name,
          do: List.keyfind(attrs, "value", 0) |> elem(1)
      end)

    view |> form("#add-form", %{"replace" => value}) |> render_change()
    :ok
  end

  defwhen ~r/^I tick "(?<label>[^"]+)"$/, %{label: "This is a notes file"}, %{view: view} do
    view |> form("#add-form", %{"notes" => "true"}) |> render_change()
    :ok
  end

  defwhen ~r/^I add the file$/, _vars, %{view: view} do
    view |> form("#add-form") |> render_submit()
    :ok
  end
end
