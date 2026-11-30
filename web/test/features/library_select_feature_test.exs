defmodule ShelfWeb.LibrarySelectFeatureTest do
  use Cabbage.Feature, file: "library-select.feature", async: false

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

  defp ids(text), do: text |> String.split(",") |> Enum.map(&String.trim/1)
  defp tags(text), do: ids(text)

  defp checkbox(title), do: ~s(input[type=checkbox][aria-label="Select #{title}"])

  defwhen ~r/^I tick the book "(?<title>[^"]+)"$/, %{title: title}, %{view: view} do
    view |> element(checkbox(title)) |> render_click()
    :ok
  end

  defthen ~r/^the book "(?<title>[^"]+)" is (?<state>ticked|not ticked)$/,
          %{title: title, state: state},
          %{view: view} do
    html = page(view)
    assert [_] = LazyHTML.query(html, checkbox(title)) |> LazyHTML.to_tree()
    checked = LazyHTML.query(html, checkbox(title) <> "[checked]") |> LazyHTML.to_tree()
    assert checked != [] == (state == "ticked")
  end

  defgiven ~r/^shelf would change the works "(?<ids>[^"]+)" to read$/, %{ids: text}, _state do
    list = ids(text)

    result = fn applied ->
      %{
        "applied" => applied,
        "matched" => length(list),
        "changed" => length(list),
        "works" =>
          for id <- list do
            %{
              "id" => id,
              "title" => "Work " <> id,
              "changes" => [%{"field" => "readStatus", "from" => "unread", "to" => "read"}]
            }
          end
      }
    end

    put_fixture("works.bulkEdit", %{
      "cases" => [
        %{
          "when" => %{"ids" => list, "set" => %{"readStatus" => "read"}, "apply" => true},
          "result" => result.(true)
        },
        %{
          "when" => %{"ids" => list, "set" => %{"readStatus" => "read"}, "apply" => false},
          "result" => result.(false)
        }
      ]
    })

    :ok
  end

  defgiven ~r/^shelf would change the works "(?<ids>[^"]+)" with the tags added "(?<add>[^"]+)" and removed "(?<remove>[^"]+)"$/,
           %{ids: text, add: add, remove: remove},
           _state do
    list = ids(text)

    put_fixture("works.bulkEdit", %{
      "cases" => [
        %{
          "when" => %{
            "ids" => list,
            "addTags" => tags(add),
            "removeTags" => tags(remove),
            "apply" => false
          },
          "result" => %{
            "applied" => false,
            "matched" => 1,
            "changed" => 1,
            "works" => [
              %{
                "id" => hd(list),
                "title" => "Work",
                "changes" => [%{"field" => "tags", "from" => "old", "to" => "to-read"}]
              }
            ]
          }
        }
      ]
    })

    :ok
  end

  defwhen ~r/^I set the reading status of the selection to "(?<status>[^"]+)"$/,
          %{status: status},
          %{view: view} do
    view |> form("#bulk-form", %{"readStatus" => status}) |> render_change()
    :ok
  end

  defwhen ~r/^I add the tags "(?<add>[^"]+)" and remove the tags "(?<remove>[^"]+)"$/,
          %{add: add, remove: remove},
          %{view: view} do
    view |> form("#bulk-form", %{"addTags" => add, "removeTags" => remove}) |> render_change()
    :ok
  end

  defwhen ~r/^I preview the changes$/, _vars, %{view: view} do
    view |> form("#bulk-form") |> render_submit()
    :ok
  end

  defgiven ~r/^shelf has the saved searches "(?<n1>[^"]+)" for "(?<q1>[^"]+)" and "(?<n2>[^"]+)" for "(?<q2>[^"]+)"$/,
           %{n1: n1, q1: q1, n2: n2, q2: q2},
           _state do
    put_fixture("savedSearches.list", %{
      "result" => %{
        "searches" => [%{"name" => n1, "query" => q1}, %{"name" => n2, "query" => q2}]
      }
    })

    :ok
  end

  defgiven ~r/^shelf saves the search "(?<name>[^"]+)" for "(?<query>[^"]+)"$/,
           %{name: name, query: query},
           _state do
    put_fixture("savedSearches.save", %{
      "cases" => [
        %{
          "when" => %{"name" => name, "query" => query},
          "result" => %{"name" => name, "query" => query}
        }
      ]
    })

    :ok
  end

  defgiven ~r/^shelf removes the saved search "(?<name>[^"]+)"$/, %{name: name}, _state do
    put_fixture("savedSearches.remove", %{
      "cases" => [%{"when" => %{"name" => name}, "result" => %{}}]
    })

    :ok
  end

  defwhen ~r/^I save the search as "(?<name>[^"]+)"$/, %{name: name}, %{view: view} do
    view |> form("#save-search-form", %{"name" => name}) |> render_submit()
    :ok
  end
end
