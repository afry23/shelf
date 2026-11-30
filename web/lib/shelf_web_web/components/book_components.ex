defmodule ShelfWebWeb.BookComponents do
  @moduledoc "Pieces that several views of a book share."
  use Phoenix.Component

  @cloths ~w(bg-red-800 bg-emerald-800 bg-sky-800 bg-amber-700 bg-violet-800 bg-stone-700)

  @doc "The cover of a work, or a spine (the title on a cloth color that belongs to the work) when there is none."
  attr :book, :map, required: true, doc: "a map with id, title, authors and hasCover"

  def cover(%{book: %{"hasCover" => true}} = assigns) do
    ~H"""
    <img
      src={"/works/#{@book["id"]}/cover"}
      alt=""
      loading="lazy"
      class="aspect-[2/3] w-full rounded object-contain object-bottom shadow"
    />
    """
  end

  def cover(assigns) do
    ~H"""
    <div
      data-spine
      aria-hidden="true"
      class={[
        "flex aspect-[2/3] w-full flex-col justify-between gap-2 overflow-hidden rounded p-3 text-white shadow",
        cloth_class(@book["id"])
      ]}
    >
      <span class="font-serif font-semibold leading-tight line-clamp-5">{@book["title"]}</span>
      <span :if={@book["authors"] != []} class="text-xs opacity-85">{Enum.join(
        @book["authors"] || [],
        ", "
      )}</span>
    </div>
    """
  end

  defp cloth_class(id), do: Enum.at(@cloths, rem(:erlang.phash2(id), 6))
end
