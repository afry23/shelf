defmodule ShelfWebWeb.TopicListLive do
  @moduledoc """
  One topic list: its works in the order to read them, moved up and down, marked as read or taken off, and the list
  renamed or deleted. A work that is read stays and counts as done. Every change goes through shelf (`lists.*`).
  """
  use ShelfWebWeb, :live_view

  alias ShelfWeb.{Format, Rpc}
  import ShelfWebWeb.BookComponents, only: [cover: 1]

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    {:ok,
     socket
     |> assign(page_title: "Reading list", id: id, list: nil, error: nil, editing: nil)
     |> load()}
  end

  defp load(socket) do
    case Rpc.call("lists.get", %{"list" => socket.assigns.id}) do
      {:ok, list} -> assign_list(socket, list)
      {:error, error} -> fail(socket, error)
    end
  end

  defp assign_list(socket, list),
    do: assign(socket, list: list, page_title: list["name"], error: nil)

  defp fail(socket, {kind, message}),
    do: assign(socket, error: Format.error_text(kind, message))

  @impl true
  def handle_event("move", %{"id" => work, "position" => position}, socket) do
    params = %{
      "list" => socket.assigns.id,
      "id" => work,
      "position" => String.to_integer(position)
    }

    case Rpc.call("lists.move", params) do
      {:ok, list} -> {:noreply, assign_list(socket, list)}
      {:error, error} -> {:noreply, fail(socket, error)}
    end
  end

  def handle_event("read", %{"id" => id}, socket),
    do:
      {:noreply,
       change(socket, "works.patch", %{"id" => id, "patch" => %{"readStatus" => "read"}})}

  def handle_event("remove", %{"id" => id}, socket),
    do: {:noreply, change(socket, "lists.remove", %{"list" => socket.assigns.id, "ids" => [id]})}

  def handle_event("start", %{"action" => action}, socket) when action in ["rename", "delete"],
    do: {:noreply, assign(socket, editing: action)}

  def handle_event("cancel", _params, socket), do: {:noreply, assign(socket, editing: nil)}

  def handle_event("rename", %{"name" => name}, socket) do
    params = %{"list" => socket.assigns.id, "name" => String.trim(name)}

    case Rpc.call("lists.rename", params) do
      {:ok, _} -> {:noreply, socket |> assign(editing: nil) |> load()}
      {:error, error} -> {:noreply, fail(socket, error)}
    end
  end

  def handle_event("delete", _params, %{assigns: %{editing: "delete"}} = socket) do
    case Rpc.call("lists.delete", %{"list" => socket.assigns.id}) do
      {:ok, _} -> {:noreply, push_navigate(socket, to: "/reading-list")}
      {:error, error} -> {:noreply, fail(socket, error)}
    end
  end

  def handle_event("delete", _params, socket), do: {:noreply, socket}

  defp change(socket, method, params) do
    case Rpc.call(method, params) do
      {:ok, _} -> load(socket)
      {:error, error} -> fail(socket, error)
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="mx-auto max-w-3xl space-y-4">
        <p><a href="/reading-list" class="link">All lists</a></p>
        <p :if={@error} role="alert" class="alert alert-error">{@error}</p>

        <%= if @list do %>
          <header class="flex flex-wrap items-center gap-3">
            <h1 class="flex-1 text-2xl font-semibold">{@list["name"]}</h1>
            <button
              type="button"
              class="btn btn-sm"
              phx-click="start"
              phx-value-action="rename"
              aria-label="Rename list"
            >
              Rename
            </button>
            <button
              type="button"
              class="btn btn-sm"
              phx-click="start"
              phx-value-action="delete"
              aria-label="Delete list"
            >
              Delete
            </button>
          </header>

          <form :if={@editing == "rename"} id="list-form" phx-submit="rename" class="flex gap-2">
            <input
              type="text"
              name="name"
              value={@list["name"]}
              maxlength="60"
              required
              aria-label="New name"
              class="input input-bordered input-sm flex-1"
            />
            <button type="submit" class="btn btn-sm btn-primary" aria-label="Save name">Save</button>
            <button type="button" class="btn btn-sm" phx-click="cancel" aria-label="Cancel">
              Cancel
            </button>
          </form>

          <div :if={@editing == "delete"} class="flex flex-wrap items-center gap-2">
            <span class="flex-1">Delete the list {@list["name"]}? The books stay.</span>
            <button
              type="button"
              class="btn btn-error btn-sm"
              phx-click="delete"
              aria-label="Confirm delete list"
            >
              Delete list
            </button>
            <button type="button" class="btn btn-sm" phx-click="cancel" aria-label="Cancel">
              Cancel
            </button>
          </div>

          <p :if={@list["total"] == 0} class="empty-state">
            No books on this list yet. Add them from the page of a book, or select several in the library.
          </p>

          <div :if={@list["total"] > 0} class="space-y-1">
            <p class="opacity-70">{@list["read"]} of {@list["total"]} read</p>
            <progress
              class="progress progress-primary w-full"
              value={@list["read"]}
              max={@list["total"]}
              aria-label={"Progress of #{@list["name"]}"}
            />
          </div>

          <ul :if={@list["total"] > 0} aria-label={@list["name"]} class="grid gap-4">
            <li
              :for={{work, position} <- Enum.with_index(@list["works"], 1)}
              id={"entry-#{work["id"]}"}
            >
              <article
                data-nav
                tabindex="-1"
                class="grid grid-cols-[5rem_1fr] gap-4 rounded border border-base-300 p-4"
              >
                <div><.cover book={work} /></div>
                <div class="grid content-start gap-1">
                  <h2 class="text-lg font-semibold">
                    {position}.
                    <a href={"/works/#{work["id"]}"} aria-label={work["title"]} class="link">
                      {work["title"]}
                    </a>
                  </h2>
                  <p :if={work["authors"] != []} class="opacity-70">
                    {Format.author_line(work["authors"])}
                  </p>
                  <p :if={work["readStatus"] == "read"} class="text-success">✓ Read</p>
                  <p :if={work["readStatus"] == "reading"} class="opacity-70">Being read</p>
                  <div class="mt-1 flex flex-wrap gap-2">
                    <button
                      type="button"
                      class="btn btn-sm"
                      phx-click="move"
                      phx-value-id={work["id"]}
                      phx-value-position={position - 1}
                      disabled={position == 1}
                      aria-label={"Move up: #{work["title"]}"}
                    >
                      ↑
                    </button>
                    <button
                      type="button"
                      class="btn btn-sm"
                      phx-click="move"
                      phx-value-id={work["id"]}
                      phx-value-position={position + 1}
                      disabled={position == @list["total"]}
                      aria-label={"Move down: #{work["title"]}"}
                    >
                      ↓
                    </button>
                    <button
                      :if={work["readStatus"] != "read"}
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
                      aria-label={"Remove from the list: #{work["title"]}"}
                    >
                      Remove
                    </button>
                  </div>
                </div>
              </article>
            </li>
          </ul>
        <% end %>
      </div>
    </Layouts.app>
    """
  end
end
