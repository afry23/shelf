defmodule ShelfWebWeb.ReadingListLive do
  @moduledoc "The works to read, the oldest first. A work leaves the list when it is read or taken off."
  use ShelfWebWeb, :live_view

  alias ShelfWeb.{Format, Rpc}
  import ShelfWebWeb.BookComponents, only: [cover: 1]

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket |> assign(page_title: "Reading list", list: nil, error: nil) |> load()}
  end

  defp load(socket) do
    case Rpc.call("readingList.list", %{}) do
      {:ok, list} -> assign(socket, list: list, error: nil)
      {:error, {kind, message}} -> assign(socket, error: Format.error_text(kind, message))
    end
  end

  @impl true
  def handle_event("read", %{"id" => id}, socket),
    do:
      {:noreply,
       change(socket, "works.patch", %{"id" => id, "patch" => %{"readStatus" => "read"}})}

  def handle_event("remove", %{"id" => id}, socket),
    do: {:noreply, change(socket, "readingList.remove", %{"id" => id})}

  # The server takes a work that is read off the list; the list is read again to show what is left.
  defp change(socket, method, params) do
    case Rpc.call(method, params) do
      {:ok, _} -> load(socket)
      {:error, {kind, message}} -> assign(socket, error: Format.error_text(kind, message))
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="mx-auto max-w-3xl space-y-4">
        <h1 class="text-2xl font-semibold">Reading list</h1>
        <p :if={@error} role="alert" class="alert alert-error">{@error}</p>

        <%= if @list do %>
          <%= if @list["total"] == 0 do %>
            <section class="empty-state">
              <h2 class="text-lg font-semibold">Your reading list is empty</h2>
              <p class="opacity-70">
                Put a book, a paper or an article on it from its page. A work leaves the list when you mark it as read.
              </p>
            </section>
          <% else %>
            <p class="opacity-70">
              {Format.plural(@list["total"], "work", "works")} to read, the oldest first.
            </p>
            <ul aria-label="Reading list" class="grid gap-4">
              <li :for={work <- @list["works"]} id={"entry-#{work["id"]}"}>
                <article
                  data-nav
                  tabindex="-1"
                  class="grid grid-cols-[5rem_1fr] gap-4 rounded border border-base-300 p-4"
                >
                  <div><.cover book={work} /></div>
                  <div class="grid content-start gap-1">
                    <h2 class="text-lg font-semibold">
                      <a href={"/works/#{work["id"]}"} aria-label={work["title"]} class="link">
                        {work["title"]}
                      </a>
                    </h2>
                    <p :if={work["authors"] != []} class="opacity-70">
                      {Format.author_line(work["authors"])}
                    </p>
                    <p :if={work["readStatus"] == "reading"} class="opacity-70">Being read</p>
                    <div class="mt-1 flex flex-wrap gap-2">
                      <button
                        type="button"
                        class="btn btn-sm"
                        phx-click="read"
                        phx-value-id={work["id"]}
                        aria-label={"Mark as read: #{work["title"]}"}
                      >
                        Mark as read
                      </button>
                      <button
                        type="button"
                        class="btn btn-sm"
                        phx-click="remove"
                        phx-value-id={work["id"]}
                        aria-label={"Remove from the reading list: #{work["title"]}"}
                      >
                        Remove
                      </button>
                    </div>
                  </div>
                </article>
              </li>
            </ul>
          <% end %>
        <% end %>
      </div>
    </Layouts.app>
    """
  end
end
