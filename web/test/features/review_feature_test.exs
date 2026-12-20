defmodule ShelfWeb.ReviewFeatureTest do
  use Cabbage.Feature, file: "review.feature", async: false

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

  # The fake shelf keeps the reviews under the fixture "reviews" (work ID => text) while it runs.
  defp reviews do
    path = System.fetch_env!("FAKE_SHELF_FIXTURES")
    path |> File.read!() |> JSON.decode!() |> Map.get("reviews", %{})
  end

  defp put_reviews(map), do: put_fixture("reviews", map)

  defgiven ~r/^the work "(?<id>[^"]+)" has no review$/, %{id: id}, _state do
    put_reviews(Map.delete(reviews(), id))
    :ok
  end

  defgiven ~r/^the work "(?<id>[^"]+)" has the review "(?<text>[^"]*)"$/,
           %{id: id, text: text},
           _state do
    put_reviews(Map.put(reviews(), id, String.replace(text, "\\n", "\n")))
    :ok
  end

  defwhen ~r/^I type the review "(?<text>[^"]*)"$/, %{text: text}, %{view: view} do
    view |> form("#review-form", %{"review" => text}) |> render_change()
    :ok
  end

  defwhen ~r/^I save the review$/, _vars, %{view: view} do
    view |> form("#review-form") |> render_submit()
    :ok
  end

  defthen ~r/^the tab "(?<label>[^"]+)" is selected$/, %{label: label}, %{view: view} do
    selected =
      page(view) |> LazyHTML.query(~s([role=tab][aria-selected="true"])) |> LazyHTML.text()

    assert String.starts_with?(selected, label)
  end

  defthen ~r/^the review field is empty$/, _vars, %{view: view} do
    assert page(view)
           |> LazyHTML.query("#review-form textarea")
           |> LazyHTML.text()
           |> String.trim() ==
             ""
  end

  defthen ~r/^the review field contains "(?<text>[^"]*)"$/, %{text: text}, %{view: view} do
    assert page(view) |> LazyHTML.query("#review-form textarea") |> LazyHTML.text() =~ text
  end

  defthen ~r/^the review preview has a "(?<tag>[^"]+)" element with the text "(?<text>[^"]*)"$/,
          %{tag: tag, text: text},
          %{view: view} do
    assert page(view) |> LazyHTML.query("#review-preview " <> tag) |> LazyHTML.text() =~ text
  end

  defthen ~r/^the review preview has no "(?<tag>[^"]+)" element$/,
          %{tag: tag},
          %{view: view} do
    assert page(view) |> LazyHTML.query("#review-preview " <> tag) |> Enum.count() == 0
  end

  defthen ~r/^shelf holds the review "(?<text>[^"]*)" for the work "(?<id>[^"]+)"$/,
          %{text: text, id: id},
          _state do
    assert reviews()[id] == text
    :ok
  end

  defthen ~r/^shelf holds no review for the work "(?<id>[^"]+)"$/, %{id: id}, _state do
    refute Map.has_key?(reviews(), id)
    :ok
  end
end
