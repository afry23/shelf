defmodule ShelfWebWeb.Notes do
  @moduledoc """
  The highlights, notes and bookmarks of a file (the reader) or of all files of a work (the page of the book): the
  state in the assigns of a LiveView, the events that change them, and the list as a component.

  A LiveView that shows them calls `init/1` in `mount`, `load/2` when it knows what to load, and sends every event
  whose name starts with `note_` to `handle/3`. It takes the names of the files from `note_names` (file ID to name)
  and may set `note_file` (the file a new note belongs to).
  """
  use Phoenix.Component

  alias ShelfWeb.{Format, Markdown, Rpc}

  @colors %{
    "yellow" => "#e9c46a",
    "green" => "#7fb685",
    "blue" => "#6ea8d9",
    "pink" => "#e58fb0",
    "orange" => "#e8955a"
  }

  @color_names ~w(yellow green blue pink orange)

  def colors, do: @colors

  @doc "The colors in the order that the reader shows them."
  def color_list, do: Enum.map(@color_names, &{&1, @colors[&1]})

  def init(socket) do
    assign(socket,
      notes: [],
      notes_loaded: false,
      notes_error: nil,
      note_editing: nil,
      note_adding: false,
      note_names: %{},
      note_file: nil
    )
  end

  @doc "Loads the annotations of `{:file, id}` or `{:work, id}`."
  def load(socket, {kind, id}) when kind in [:file, :work] do
    case Rpc.call("annotations.list", %{Atom.to_string(kind) => id}) do
      {:ok, list} ->
        assign(socket, notes: list, notes_loaded: true, notes_error: nil)

      {:error, {k, message}} ->
        assign(socket, notes_loaded: true, notes_error: Format.error_text(k, message))
    end
  end

  # -- events

  def handle("note_edit", %{"id" => id}, socket), do: assign(socket, note_editing: id)
  def handle("note_cancel", _params, socket), do: assign(socket, note_editing: nil)

  def handle("note_save", %{"note_id" => id, "note" => text}, socket) do
    note = if String.trim(text) == "", do: nil, else: text

    change(socket, id, %{"note" => note}, fn socket -> assign(socket, note_editing: nil) end)
  end

  def handle("note_color", %{"id" => id, "color" => color}, socket),
    do: change(socket, id, %{"color" => color}, & &1)

  def handle("note_delete", %{"id" => id}, socket) do
    case find(socket, id) do
      nil ->
        socket

      annotation ->
        case Rpc.call("annotations.delete", %{"file" => annotation["file"], "annotation" => id}) do
          {:ok, _} ->
            assign(socket,
              notes: Enum.reject(socket.assigns.notes, &(&1["id"] == id)),
              notes_error: nil
            )

          {:error, {k, message}} ->
            assign(socket, notes_error: Format.error_text(k, message))
        end
    end
  end

  def handle("note_new", _params, socket), do: assign(socket, note_adding: true)
  def handle("note_new_cancel", _params, socket), do: assign(socket, note_adding: false)

  def handle("note_add", %{"note" => text}, %{assigns: %{note_file: file}} = socket)
      when is_binary(file),
      do: add(socket, %{"kind" => "note", "note" => text}) |> assign(note_adding: false)

  @doc "Adds an annotation of the open file (`draft` as the rpc method takes it) and returns the socket."
  def add(%{assigns: %{note_file: file}} = socket, draft) do
    case Rpc.call("annotations.add", Map.put(draft, "file", file)) do
      {:ok, created} ->
        annotation = Map.delete(created, "created")

        notes =
          if Enum.any?(socket.assigns.notes, &(&1["id"] == annotation["id"])),
            do: socket.assigns.notes,
            else: socket.assigns.notes ++ [annotation]

        assign(socket, notes: notes, notes_error: nil)

      {:error, {k, message}} ->
        assign(socket, notes_error: Format.error_text(k, message))
    end
  end

  defp find(socket, id), do: Enum.find(socket.assigns.notes, &(&1["id"] == id))

  defp change(socket, id, patch, after_ok) do
    case find(socket, id) do
      nil ->
        socket

      annotation ->
        case Rpc.call("annotations.update", %{
               "file" => annotation["file"],
               "annotation" => id,
               "patch" => patch
             }) do
          {:ok, updated} ->
            notes = Enum.map(socket.assigns.notes, &if(&1["id"] == id, do: updated, else: &1))
            after_ok.(assign(socket, notes: notes, notes_error: nil))

          {:error, {k, message}} ->
            assign(socket, notes_error: Format.error_text(k, message))
        end
    end
  end

  # -- the list

  attr :notes, :list, required: true
  attr :loaded, :boolean, default: true
  attr :error, :string, default: nil
  attr :editing, :string, default: nil
  attr :names, :map, default: %{}
  attr :href, :any, default: nil, doc: "a function from an annotation to the address of its place"

  attr :go, :boolean,
    default: false,
    doc: "true: a place is a button that asks the reader to go there"

  def note_list(assigns) do
    ~H"""
    <p :if={@notes == []} class={["text-sm opacity-80", @loaded && "empty-state"]}>
      {if @loaded, do: "No highlights, notes or bookmarks yet.", else: "Loading…"}
    </p>
    <ul :if={@notes != []} aria-label="Notes" class="grid gap-4">
      <li
        :for={a <- @notes}
        id={"note-#{a["id"]}"}
        class="grid gap-1 border-t border-base-300 pt-2"
      >
        <%= cond do %>
          <% a["quote"] -> %>
            <.place
              annotation={a}
              href={@href}
              go={@go}
              label={label_of(a)}
              style={"border-left: 4px solid #{color(a)}"}
            >
              {a["quote"]["exact"]}
            </.place>
          <% a["kind"] == "bookmark" -> %>
            <.place annotation={a} href={@href} go={@go} label={label_of(a)}>
              {Format.place_name(a["locator"])}
            </.place>
          <% true -> %>
            <p class="text-sm opacity-70">
              Note for the file{if @names[a["file"]], do: " " <> @names[a["file"]]}
            </p>
        <% end %>

        <%= if @editing == a["id"] do %>
          <form id="note-form" phx-submit="note_save" class="grid gap-2">
            <input type="hidden" name="note_id" value={a["id"]} />
            <textarea name="note" aria-label="Note" rows="4" class="textarea textarea-bordered">{a["note"]}</textarea>
            <p class="flex gap-2">
              <button type="submit" class="btn btn-sm btn-primary">Save note</button>
              <button
                type="button"
                class="btn btn-sm"
                phx-click="note_cancel"
                aria-label="Cancel the note"
              >
                Cancel
              </button>
            </p>
          </form>
        <% else %>
          <div :if={a["note"]} class="prose prose-sm max-w-none">{Markdown.note(a["note"])}</div>
          <p class="flex flex-wrap items-center gap-2">
            <button
              type="button"
              class="btn btn-xs"
              phx-click="note_edit"
              phx-value-id={a["id"]}
              aria-label={edit_label(a) <> ": " <> label_of(a)}
            >
              {edit_label(a)}
            </button>
            <span
              :if={a["kind"] == "highlight" and a["color"]}
              role="group"
              aria-label="Color"
              class="flex gap-1"
            >
              <button
                :for={{name, value} <- color_list()}
                type="button"
                class="size-4 rounded-full border border-base-300"
                style={"background: #{value}"}
                phx-click="note_color"
                phx-value-id={a["id"]}
                phx-value-color={name}
                aria-label={"Color #{name}: #{label_of(a)}"}
                aria-pressed={to_string(a["color"] == name)}
              ></button>
            </span>
            <button
              type="button"
              class="btn btn-xs"
              phx-click="note_delete"
              phx-value-id={a["id"]}
              aria-label={delete_label(a) <> ": " <> label_of(a)}
            >
              {delete_label(a)}
            </button>
          </p>
        <% end %>
      </li>
    </ul>
    <p :if={@error} role="alert" class="alert alert-error">{@error}</p>
    """
  end

  attr :annotation, :map, required: true
  attr :href, :any, default: nil
  attr :go, :boolean, default: false
  attr :style, :string, default: nil
  attr :label, :string, required: true
  slot :inner_block, required: true

  defp place(%{href: href} = assigns) when is_function(href) do
    ~H"""
    <a href={@href.(@annotation)} aria-label={@label} style={@style} class="link block pl-2">{render_slot(
      @inner_block
    )}</a>
    """
  end

  defp place(%{go: true} = assigns) do
    ~H"""
    <button
      type="button"
      phx-click="note_go"
      phx-value-id={@annotation["id"]}
      style={@style}
      class="block pl-2 text-left"
    >
      {render_slot(@inner_block)}
    </button>
    """
  end

  defp place(assigns) do
    ~H"""
    <p style={@style} class="pl-2">{render_slot(@inner_block)}</p>
    """
  end

  defp color(a), do: Map.get(@colors, a["color"] || "yellow", "#e9c46a")

  # The words that tell the buttons of one annotation from those of the next in the label.
  defp label_of(%{"quote" => %{"exact" => exact}}), do: String.slice(exact, 0, 40)
  defp label_of(%{"kind" => "bookmark", "locator" => l}), do: Format.place_name(l)
  defp label_of(a), do: a["id"]

  # shelf leaves "note" out when there is none.
  defp edit_label(%{"kind" => "bookmark"} = a),
    do: if(a["note"], do: "Edit label", else: "Add label")

  defp edit_label(a), do: if(a["note"], do: "Edit note", else: "Add note")

  defp delete_label(%{"kind" => "highlight"}), do: "Delete highlight"
  defp delete_label(%{"kind" => "bookmark"}), do: "Delete bookmark"
  defp delete_label(_), do: "Delete note"
end
