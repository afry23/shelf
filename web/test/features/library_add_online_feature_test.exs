defmodule ShelfWeb.LibraryAddOnlineFeatureTest do
  use Cabbage.Feature, file: "library-add-online.feature", async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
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

  defwhen ~r/^I give the new work the web address "(?<url>[^"]*)"$/, %{url: url}, %{view: view} do
    view |> form("#new-work", %{"url" => url}) |> render_change()
    :ok
  end

  defwhen ~r/^I fill the new work with the title "(?<title>[^"]*)" and the author "(?<author>[^"]*)"$/,
          %{title: title, author: author},
          %{view: view} do
    view |> form("#new-work", %{"title" => title, "author" => author}) |> render_change()
    :ok
  end

  defwhen ~r/^I create the work$/, _vars, %{view: view} do
    view |> form("#new-work") |> render_submit()
    :ok
  end
end
