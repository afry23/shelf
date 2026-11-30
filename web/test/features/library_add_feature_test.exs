defmodule ShelfWeb.LibraryAddFeatureTest do
  use Cabbage.Feature, file: "library-add.feature", async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import ShelfWeb.ShelfFixtures
  import_steps(ShelfWeb.HttpSteps)
  import_steps(ShelfWeb.LiveSteps)

  @endpoint ShelfWebWeb.Endpoint

  setup do
    {:ok, %{view: nil}}
  end

  defwhen ~r/^I choose the file for the new work "(?<name>[^"]+)" with the content "(?<content>[^"]*)"$/,
          %{name: name, content: content},
          %{view: view} do
    view
    |> file_input("#new-work", :file, [
      %{name: name, content: content, type: "application/octet-stream"}
    ])
    |> render_upload(name)

    :ok
  end

  defwhen ~r/^I fill the new work with the title "(?<title>[^"]*)", the author "(?<author>[^"]*)", the year "(?<year>[^"]*)" and the type "(?<kind>[^"]*)"$/,
          %{title: title, author: author, year: year, kind: kind},
          %{view: view} do
    view
    |> form("#new-work", %{"title" => title, "author" => author, "year" => year, "kind" => kind})
    |> render_change()

    :ok
  end

  defwhen ~r/^I give the new work the year "(?<year>[^"]+)"$/, %{year: year}, %{view: view} do
    view |> form("#new-work", %{"year" => year}) |> render_change()
    :ok
  end

  defwhen ~r/^I create the work$/, _vars, %{view: view} do
    view |> form("#new-work") |> render_submit()
    :ok
  end

  defgiven ~r/^shelf fetches the paper "(?<paper>[^"]+)" as the work "(?<id>[^"]+)"$/,
           %{paper: paper, id: id},
           _state do
    put_fixture("works.fetch", %{
      "cases" => [
        %{
          "when" => %{"paper" => paper},
          "result" => %{
            "work" => id,
            "title" => "Attention Is All You Need",
            "file" => "1706.03762.pdf",
            "folder" => "Papers/x",
            "source" => "arxiv",
            "warnings" => []
          }
        }
      ]
    })

    :ok
  end

  defwhen ~r/^I fetch the paper "(?<paper>[^"]*)"$/, %{paper: paper}, %{view: view} do
    view |> form("#add-paper", %{"paper" => paper}) |> render_submit()
    :ok
  end
end
