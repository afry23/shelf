defmodule ShelfWeb.LiveHelpers do
  @moduledoc "Looking at a rendered LiveView."

  import Phoenix.LiveViewTest

  def button(label), do: ~s(button[aria-label="#{label}"])
  def page(view), do: view |> render() |> LazyHTML.from_fragment()

  def text(view),
    do: view |> page() |> LazyHTML.text() |> String.replace(~r/\s+/, " ")

  @doc """
  The aria-label of the first labelled link in each item of the list with that aria-label (one entry per item: a
  passage link inside a search result is not an item).
  """
  def items(view, list) do
    page(view)
    |> LazyHTML.query(~s(ul[aria-label="#{list}"] > li))
    |> LazyHTML.to_tree()
    |> Enum.map(fn li ->
      [li]
      |> LazyHTML.from_tree()
      |> LazyHTML.query("a[aria-label]")
      |> LazyHTML.attribute("aria-label")
      |> List.first()
    end)
  end
end
