defmodule ShelfWeb.ReadingListTagsFeatureTest do
  use Cabbage.Feature, file: "reading-list-tags.feature", async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import ShelfWeb.ShelfFixtures
  import_steps(ShelfWeb.HttpSteps)
  import_steps(ShelfWeb.LiveSteps)
  import_steps(ShelfWeb.TagSteps)

  @endpoint ShelfWebWeb.Endpoint

  setup do
    {:ok, %{view: nil}}
  end

  defgiven ~r/^the work "(?<id>[^"]+)" is on the reading list$/, %{id: id}, _state do
    {:ok, _} = ShelfWeb.Rpc.call("readingList.add", %{"id" => id})
    :ok
  end

  defgiven ~r/^the tag tree "(?<root>[^"]+)" with the child "(?<child>[^"]+)" and the tag "(?<other>[^"]+)"$/,
           %{root: root, child: child, other: other},
           _state do
    use_fixtures(tmp_dir("tags"))
    start_pool([])

    node = fn path, works, children ->
      %{
        "name" => path |> String.split("/") |> List.last(),
        "path" => path,
        "works" => works,
        "direct" => works,
        "children" => children
      }
    end

    put_fixture("tags.list", %{
      "result" => %{
        "tags" => 3,
        "roots" => [
          node.(root, 2, [node.(child, 2, [])]),
          node.(other, 4, [])
        ]
      }
    })

    :ok
  end

  defwhen ~r/^I rename the tag to "(?<name>[^"]+)"$/, %{name: name}, %{view: view} do
    view |> form("#tag-form", %{"text" => name}) |> render_submit()
    :ok
  end

  defwhen ~r/^I merge the tag into "(?<name>[^"]+)"$/, %{name: name}, %{view: view} do
    view |> form("#tag-form", %{"text" => name}) |> render_submit()
    :ok
  end
end
