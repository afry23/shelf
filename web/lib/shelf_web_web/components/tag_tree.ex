defmodule ShelfWebWeb.TagTree do
  @moduledoc """
  The tags as folders beside the library (F-APP-23). The component only draws; the library page holds the state and
  handles the events (`tag_open`, `tag_pick`, `tag_all`, `tag_untagged`, `tag_menu`, `tag_edit`, `tag_rename`,
  `tag_merge`, `tag_delete`, `tag_cancel`).
  """
  use ShelfWebWeb, :html

  alias ShelfWeb.Format

  attr :tree, :map, required: true, doc: "the answer of tags.list"
  attr :open, :any, required: true, doc: "the paths of the open folders"
  attr :selected, :list, required: true, doc: "the tags that the query names, in lower case"

  attr :untagged, :boolean,
    required: true,
    doc: "true when the query asks for the works without a tag"

  attr :action, :any,
    default: nil,
    doc: "nil, or {what, path} of the folder that is being changed"

  attr :error, :string, default: nil

  attr :merge, :string,
    default: nil,
    doc: "the folder to merge into, after a rename onto its name"

  def tag_tree(assigns) do
    ~H"""
    <section aria-label="Tags">
      <h3 class="font-semibold">Tags</h3>
      <p :if={@error} role="alert" class="alert alert-error">{@error}</p>
      <button
        type="button"
        phx-click="tag_all"
        aria-label="All books"
        aria-pressed={to_string(@selected == [] and not @untagged)}
        class={row_class(@selected == [] and not @untagged)}
      >
        All books
      </button>
      <ul class="mt-1">
        <.folder
          :for={node <- @tree["roots"]}
          node={node}
          open={@open}
          selected={@selected}
          action={@action}
          merge={@merge}
        />
      </ul>
      <button
        type="button"
        phx-click="tag_untagged"
        aria-label="Untagged"
        aria-pressed={to_string(@untagged)}
        class={row_class(@untagged)}
      >
        <span>Untagged</span><span class="opacity-70">{@tree["untagged"]}</span>
      </button>
    </section>
    """
  end

  attr :node, :map, required: true
  attr :open, :any, required: true
  attr :selected, :list, required: true
  attr :action, :any, required: true
  attr :merge, :string, required: true

  defp folder(assigns) do
    path = assigns.node["path"]

    assigns =
      assign(assigns,
        path: path,
        opened: MapSet.member?(assigns.open, path),
        pressed: String.downcase(path) in assigns.selected,
        what:
          case assigns.action do
            {what, ^path} -> what
            _ -> nil
          end
      )

    ~H"""
    <li>
      <div class="group flex items-center gap-1">
        <button
          :if={@node["children"] != []}
          type="button"
          class="btn btn-ghost btn-xs btn-square"
          phx-click="tag_open"
          phx-value-path={@path}
          aria-expanded={to_string(@opened)}
          aria-label={"#{if @opened, do: "Close", else: "Open"} folder #{@path}"}
        >
          <.icon
            name={if @opened, do: "hero-chevron-down-micro", else: "hero-chevron-right-micro"}
            class="size-4"
          />
        </button>
        <span :if={@node["children"] == []} class="w-6 shrink-0"></span>
        <button
          type="button"
          phx-click="tag_pick"
          phx-value-path={@path}
          aria-label={"Tag: #{@path}"}
          aria-pressed={to_string(@pressed)}
          class={[row_class(@pressed), "min-w-0"]}
        >
          <span class="truncate">
            <.icon name="hero-folder-micro" class="size-4 opacity-60" /> {@node["name"]}
          </span>
          <span class="opacity-70" data-tag-count={@path}>{@node["works"]}</span>
        </button>
        <button
          type="button"
          class="btn btn-ghost btn-xs btn-square"
          phx-click="tag_menu"
          phx-value-path={@path}
          aria-label={"Actions for #{@path}"}
        >
          <.icon name="hero-ellipsis-horizontal-micro" class="size-4" />
        </button>
      </div>

      <div :if={@what == :menu} class="flex gap-2 py-1 pl-7">
        <button
          type="button"
          class="btn btn-xs"
          phx-click="tag_edit"
          phx-value-what="rename"
          phx-value-path={@path}
          aria-label={"Rename #{@path}"}
        >
          Rename
        </button>
        <button
          type="button"
          class="btn btn-xs"
          phx-click="tag_edit"
          phx-value-what="delete"
          phx-value-path={@path}
          aria-label={"Delete #{@path}"}
        >
          Delete
        </button>
      </div>

      <form :if={@what == :rename} id="tag-rename" phx-submit="tag_rename" class="space-y-2 py-1 pl-7">
        <label class="grid gap-1 text-sm">
          New name
          <input
            type="text"
            name="text"
            value={@path}
            required
            autocomplete="off"
            class="input input-bordered input-sm w-full"
          />
        </label>
        <div class="flex flex-wrap gap-2">
          <button type="submit" class="btn btn-primary btn-xs">Rename tag</button>
          <button
            :if={@merge}
            type="button"
            class="btn btn-warning btn-xs"
            phx-click="tag_merge"
            aria-label={"Merge into #{@merge}"}
          >
            Merge into {@merge}
          </button>
          <button type="button" class="btn btn-xs" phx-click="tag_cancel" aria-label="Cancel">
            Cancel
          </button>
        </div>
      </form>

      <div :if={@what == :delete} class="space-y-2 py-1 pl-7 text-sm">
        <p>
          Delete {@path} and the folders in it from {Format.plural(@node["works"], "book", "books")}? The books stay.
        </p>
        <div class="flex flex-wrap gap-2">
          <button
            type="button"
            class="btn btn-error btn-xs"
            phx-click="tag_delete"
            aria-label={"Confirm delete #{@path}"}
          >
            Delete tag
          </button>
          <button type="button" class="btn btn-xs" phx-click="tag_cancel" aria-label="Cancel">
            Cancel
          </button>
        </div>
      </div>

      <ul :if={@opened and @node["children"] != []} class="pl-4">
        <.folder
          :for={child <- @node["children"]}
          node={child}
          open={@open}
          selected={@selected}
          action={@action}
          merge={@merge}
        />
      </ul>
    </li>
    """
  end

  defp row_class(active),
    do: [
      "flex w-full items-center justify-between gap-3 rounded px-2 py-0.5 text-left hover:bg-base-200",
      active && "bg-primary text-primary-content"
    ]
end
