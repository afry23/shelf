defmodule ShelfWebWeb.ReadingListLive do
  @moduledoc """
  The works to read, the oldest first; a work leaves that list when it is read or taken off. Above it the topic lists
  with their progress.
  """
  use ShelfWebWeb, :live_view

  alias ShelfWeb.{Format, Rpc}
  import ShelfWebWeb.BookComponents, only: [cover: 1]

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(page_title: "Reading list", list: nil, error: nil, topics: nil, topic_error: nil)
     |> load()
     |> load_topics()}
  end

  defp load(socket) do
    case Rpc.call("readingList.list", %{}) do
      {:ok, list} -> assign(socket, list: list, error: nil)
      {:error, {kind, message}} -> assign(socket, error: Format.error_text(kind, message))
    end
  end

  defp load_topics(socket) do
    case Rpc.call("lists.list", %{}) do
      {:ok, %{"lists" => topics}} -> assign(socket, topics: topics)
      {:error, {kind, message}} -> assign(socket, topic_error: Format.error_text(kind, message))
    end
  end

  @impl true
  def handle_event("new_list", %{"name" => name}, socket) do
    case Rpc.call("lists.create", %{"name" => String.trim(name)}) do
      {:ok, _} ->
        {:noreply, socket |> assign(topic_error: nil) |> load_topics()}

      {:error, {kind, message}} ->
        {:noreply, assign(socket, topic_error: Format.error_text(kind, message))}
    end
  end

  def handle_event("read", %{"id" => id}, socket),
    do:
      {:noreply,
       change(socket, "works.patch", %{"id" => id, "patch" => %{"readStatus" => "read"}})}

  def handle_event("remove", %{"id" => id}, socket),
    do: {:noreply, change(socket, "readingList.remove", %{"id" => id})}

  # The server takes a work that is read off the list; the list is read again to show what is left.
  defp change(socket, method, params) do
    case Rpc.call(method, params) do
      {:ok, _} -> socket |> load() |> load_topics()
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

        <section :if={@topics || @topic_error} class="space-y-3">
          <h2 class="text-lg font-semibold">Topics</h2>
          <p :if={@topic_error} role="alert" class="alert alert-error">{@topic_error}</p>
          <p :if={@topics == []} class="opacity-70">
            No topic lists yet. Make one for a subject, such as "Go Programming".
          </p>
          <ul
            :if={@topics not in [nil, []]}
            aria-label="Topic lists"
            class="grid gap-2 sm:grid-cols-2"
          >
            <li :for={topic <- @topics} class="rounded border border-base-300 p-3">
              <a href={"/reading-list/#{topic["id"]}"} aria-label={topic["name"]} class="link">
                {topic["name"]}
              </a>
              <p class="text-sm opacity-70">{topic["read"]} of {topic["total"]} read</p>
              <progress
                class="progress progress-primary w-full"
                value={topic["read"]}
                max={max(topic["total"], 1)}
                aria-label={"Progress of #{topic["name"]}"}
              />
            </li>
          </ul>
          <form id="new-list-form" phx-submit="new_list" class="flex gap-2">
            <input
              type="text"
              name="name"
              maxlength="60"
              required
              placeholder="New topic list"
              aria-label="Name of the new list"
              class="input input-bordered input-sm flex-1"
            />
            <button type="submit" class="btn btn-sm" aria-label="Create list">Create list</button>
          </form>
        </section>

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
