defmodule ShelfWebWeb.TagsLive do
  @moduledoc "The tag tree. A tag is renamed, merged into another one or deleted; shelf changes the works."
  use ShelfWebWeb, :live_view

  alias ShelfWeb.{Format, Rpc}

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(page_title: "Tags", tree: nil, error: nil, message: nil, editing: nil)
     |> load()}
  end

  defp load(socket) do
    case Rpc.call("tags.list", %{}) do
      {:ok, tree} -> assign(socket, tree: tree, error: nil)
      {:error, {kind, message}} -> assign(socket, error: Format.error_text(kind, message))
    end
  end

  @impl true
  def handle_event("start", %{"path" => path, "action" => action}, socket)
      when action in ["rename", "merge", "delete"],
      do: {:noreply, assign(socket, editing: {path, action})}

  def handle_event("cancel", _params, socket), do: {:noreply, assign(socket, editing: nil)}

  def handle_event("delete", _params, %{assigns: %{editing: {path, "delete"}}} = socket) do
    case Rpc.call("tags.delete", %{"tag" => path}) do
      {:ok, done} ->
        message =
          "Deleted #{done["tag"]} from #{Format.plural(done["changed"], "work", "works")}."

        {:noreply, socket |> assign(message: message, editing: nil) |> load()}

      {:error, {kind, message}} ->
        {:noreply, assign(socket, error: Format.error_text(kind, message))}
    end
  end

  def handle_event("delete", _params, socket), do: {:noreply, socket}

  def handle_event("submit", %{"text" => text}, %{assigns: %{editing: {path, action}}} = socket) do
    text = String.trim(text)

    {method, params} =
      if action == "rename",
        do: {"tags.rename", %{"from" => path, "to" => text}},
        else: {"tags.merge", %{"from" => path, "into" => text}}

    case Rpc.call(method, params) do
      {:ok, done} ->
        verb = if action == "rename", do: "Renamed", else: "Merged"
        joiner = if action == "rename", do: "to", else: "into"

        message =
          "#{verb} #{done["from"]} #{joiner} #{done["to"]} on #{Format.plural(done["changed"], "work", "works")}."

        {:noreply, socket |> assign(message: message, editing: nil) |> load()}

      {:error, {kind, message}} ->
        {:noreply, assign(socket, error: Format.error_text(kind, message))}
    end
  end

  def handle_event("submit", _params, socket), do: {:noreply, socket}

  defp editing?({path, _}, path), do: true
  defp editing?(_, _), do: false

  attr :item, :map, required: true
  attr :editing, :any, required: true

  defp tag_node(assigns) do
    ~H"""
    <li>
      <div class="flex flex-wrap items-center gap-x-3 gap-y-1 border-t border-base-300 py-1">
        <a
          href={"/library?q=" <> URI.encode_www_form("tag:" <> @item["path"])}
          aria-label={@item["name"]}
          class="link"
        >
          {@item["name"]}
        </a>
        <span class="text-sm opacity-70">{Format.plural(@item["works"], "work", "works")}</span>
        <span class="ml-auto flex gap-2">
          <button
            type="button"
            class="btn btn-xs"
            phx-click="start"
            phx-value-path={@item["path"]}
            phx-value-action="rename"
            aria-label={"Rename #{@item["path"]}"}
          >
            Rename
          </button>
          <button
            type="button"
            class="btn btn-xs"
            phx-click="start"
            phx-value-path={@item["path"]}
            phx-value-action="merge"
            aria-label={"Merge #{@item["path"]}"}
          >
            Merge
          </button>
          <button
            type="button"
            class="btn btn-xs"
            phx-click="start"
            phx-value-path={@item["path"]}
            phx-value-action="delete"
            aria-label={"Delete #{@item["path"]}"}
          >
            Delete
          </button>
        </span>
      </div>
      <div
        :if={@editing == {@item["path"], "delete"}}
        class="flex flex-wrap items-center gap-2 pb-2"
      >
        <span class="flex-1">
          Delete {@item["path"]} and the tags below it from {Format.plural(
            @item["works"],
            "work",
            "works"
          )}? The books stay.
        </span>
        <button
          type="button"
          class="btn btn-error btn-sm"
          phx-click="delete"
          aria-label={"Confirm delete #{@item["path"]}"}
        >
          Delete tag
        </button>
        <button type="button" class="btn btn-sm" phx-click="cancel" aria-label="Cancel">Cancel</button>
      </div>
      <form
        :if={editing?(@editing, @item["path"]) and elem(@editing, 1) != "delete"}
        id="tag-form"
        phx-submit="submit"
        class="flex flex-wrap items-end gap-2 pb-2"
      >
        <label class="grid flex-1 gap-1">
          {if elem(@editing, 1) == "rename", do: "New name", else: "Merge into"}
          <input
            type="text"
            name="text"
            value={if elem(@editing, 1) == "rename", do: @item["path"], else: ""}
            required
            autocomplete="off"
            class="input input-bordered input-sm"
          />
        </label>
        <button type="submit" class="btn btn-primary btn-sm">
          {if elem(@editing, 1) == "rename", do: "Rename tag", else: "Merge tag"}
        </button>
        <button type="button" class="btn btn-sm" phx-click="cancel" aria-label="Cancel">Cancel</button>
      </form>
      <ul :if={@item["children"] != []} class="pl-5">
        <.tag_node :for={child <- @item["children"]} item={child} editing={@editing} />
      </ul>
    </li>
    """
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="mx-auto max-w-3xl space-y-4">
        <h1 class="text-2xl font-semibold">Tags</h1>
        <p :if={@message} role="status" class="border-l-4 border-primary bg-base-200 p-2">
          {@message} Undo with <code>shelf undo</code>.
        </p>
        <p :if={@error} role="alert" class="alert alert-error">{@error}</p>

        <%= if @tree do %>
          <%= if @tree["tags"] == 0 do %>
            <section class="empty-state">
              <h2 class="text-lg font-semibold">No tags yet</h2>
              <p class="opacity-70">Tag a book on its page, or with <code>shelf tag add</code>.</p>
            </section>
          <% else %>
            <p class="opacity-70">
              {Format.plural(@tree["tags"], "tag", "tags")}. A tag with a slash is below the tag before it, for example <code>cloud/azure</code>.
            </p>
            <ul aria-label="Tags">
              <.tag_node :for={root <- @tree["roots"]} item={root} editing={@editing} />
            </ul>
          <% end %>
        <% end %>
      </div>
    </Layouts.app>
    """
  end
end
