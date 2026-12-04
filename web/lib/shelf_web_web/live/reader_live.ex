defmodule ShelfWebWeb.ReaderLive do
  @moduledoc """
  The reader of a file. An EPUB or a PDF is drawn by a script in the browser (the `Reader` hook); this view hands the
  hook the address of the file, the place where the person stopped and the highlights, and takes what the hook
  reports: the place (kept by shelf at most every 30 seconds, as the hook decides), new highlights, bookmarks, and
  the request to quote a passage. The notes panel is drawn here. An article (Markdown) is drawn here as well.
  """
  use ShelfWebWeb, :live_view

  alias ShelfWeb.{Files, Format, Markdown, Rpc}
  alias ShelfWebWeb.Notes

  @readable ~w(epub pdf md)

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    socket = socket |> Notes.init() |> assign(page_title: "Reader", id: id, saved: nil)
    {:ok, open(socket, id)}
  end

  defp open(socket, id) do
    with [work, _name] <- String.split(id, "~", parts: 2),
         {:ok, book} <- Rpc.call("works.get", %{"id" => work}),
         file when file != nil <- Enum.find(book["files"], &(&1["id"] == id)) do
      socket
      |> assign(
        phase: if(file["format"] in @readable, do: :ready, else: :no_reader),
        book: book,
        file: file,
        page_title: book["title"],
        note_file: id,
        note_names: Map.new(book["files"], &{&1["id"], &1["name"]}),
        saved: get_in(file, ["progress", "locator"]),
        article: nil,
        error: nil
      )
      |> load_notes()
      |> article()
    else
      {:error, {kind, message}} when kind not in [:not_found] ->
        assign(socket, phase: :error, error: Format.error_text(kind, message))

      _ ->
        assign(socket, phase: :missing)
    end
  end

  defp load_notes(%{assigns: %{phase: :ready, id: id}} = socket),
    do: Notes.load(socket, {:file, id})

  defp load_notes(socket), do: socket

  defp article(%{assigns: %{phase: :ready, file: %{"format" => "md"}, id: id}} = socket) do
    case Files.read_text(id) do
      {:ok, text} -> assign(socket, article: Markdown.article(text, id))
      {:error, message} -> assign(socket, error: message)
    end
  end

  defp article(socket), do: socket

  # -- what the hook reports

  @impl true
  def handle_event("progress", %{"locator" => locator}, socket) when is_binary(locator) do
    case Rpc.call("files.progress", %{"id" => socket.assigns.id, "locator" => locator}) do
      {:ok, _} -> {:noreply, assign(socket, saved: locator)}
      {:error, _} -> {:noreply, socket}
    end
  end

  def handle_event("annotate", params, socket) do
    draft = Map.take(params, ~w(kind locator quote color rects note))
    {:noreply, socket |> Notes.add(draft) |> sync()}
  end

  # The bookmark at the place: set, or taken away when there is one.
  def handle_event("bookmark", %{"locator" => locator}, socket) do
    case Enum.find(
           socket.assigns.notes,
           &(&1["kind"] == "bookmark" and &1["locator"] == locator)
         ) do
      nil ->
        {:noreply, socket |> Notes.add(%{"kind" => "bookmark", "locator" => locator}) |> sync()}

      existing ->
        {:noreply,
         socket |> then(&Notes.handle("note_delete", %{"id" => existing["id"]}, &1)) |> sync()}
    end
  end

  def handle_event("quote", %{"passage" => passage} = params, socket) do
    args = %{"id" => socket.assigns.id, "quote" => passage, "locator" => params["locator"]}

    case Rpc.call("files.quote", args) do
      {:ok, %{"text" => text}} ->
        {:noreply, push_event(socket, "quote", %{text: text})}

      {:error, {k, message}} ->
        {:noreply, push_event(socket, "quote", %{error: Format.error_text(k, message)})}
    end
  end

  def handle_event("note_go", %{"id" => id}, socket) do
    case Enum.find(socket.assigns.notes, &(&1["id"] == id)) do
      %{"locator" => locator} when is_binary(locator) ->
        {:noreply, push_event(socket, "go", %{locator: locator})}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("note_" <> _ = event, params, socket),
    do: {:noreply, socket |> then(&Notes.handle(event, params, &1)) |> sync()}

  # The hook draws the highlights; it gets the list again after every change.
  defp sync(socket), do: push_event(socket, "annotations", %{items: socket.assigns.notes})

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} wide={@phase == :ready and @article == nil}>
      <%= case @phase do %>
        <% :ready -> %>
          <div class="space-y-3">
            <header class="flex flex-wrap items-center gap-x-3 gap-y-1">
              <a
                href={"/works/#{@book["id"]}"}
                aria-label="Back to the book"
                class="btn btn-ghost btn-sm -ml-3"
              >
                <.icon name="hero-arrow-left-micro" class="size-4" /> Back to the book
              </a>
              <h1 class="min-w-0 truncate font-serif text-xl font-semibold">{@book["title"]}</h1>
            </header>
            <p :if={@error} role="alert" class="alert alert-error">{@error}</p>
            <span id="reader-state" hidden data-saved={@saved}></span>

            <div class="flex flex-col gap-4 lg:flex-row">
              <section class="min-w-0 flex-1">
                <div
                  :if={@file["format"] in ["epub", "pdf"]}
                  id="reader"
                  phx-hook="Reader"
                  phx-update="ignore"
                  data-format={@file["format"]}
                  data-file={@file["id"]}
                  data-name={@file["name"]}
                  data-citable={to_string(@book["citeKey"] != nil)}
                  data-url={"/files/#{URI.encode(@file["id"], &URI.char_unreserved?/1)}"}
                  data-progress={get_in(@file, ["progress", "locator"])}
                  data-annotations={JSON.encode!(@notes)}
                  aria-label={@book["title"]}
                  class="h-[calc(100dvh-11rem)] min-h-96 w-full rounded-box border border-base-300 shadow-sm"
                >
                </div>
                <article :if={@article} aria-label={@book["title"]} class="prose mx-auto max-w-2xl">
                  {@article}
                </article>
              </section>

              <aside
                aria-label="Notes"
                class="w-full space-y-3 lg:w-72 lg:flex-none lg:border-l lg:border-base-300 lg:pl-4 2xl:w-80"
              >
                <h2 class="text-lg font-semibold">Notes</h2>
                <%= if @note_adding do %>
                  <form id="note-add-form" phx-submit="note_add" class="grid gap-2">
                    <textarea
                      name="note"
                      aria-label="Note"
                      rows="4"
                      class="textarea textarea-bordered"
                    ></textarea>
                    <p class="flex gap-2">
                      <button type="submit" class="btn btn-sm btn-primary">Save note</button>
                      <button
                        type="button"
                        class="btn btn-sm"
                        phx-click="note_new_cancel"
                        aria-label="Cancel the new note"
                      >
                        Cancel
                      </button>
                    </p>
                  </form>
                <% else %>
                  <button
                    type="button"
                    class="btn btn-sm"
                    phx-click="note_new"
                    aria-label="Add a note for this file"
                  >
                    Add a note for this file
                  </button>
                <% end %>
                <Notes.note_list
                  notes={@notes}
                  loaded={@notes_loaded}
                  error={@notes_error}
                  editing={@note_editing}
                  names={@note_names}
                  go={true}
                />
              </aside>
            </div>
          </div>
        <% :no_reader -> %>
          <section class="empty-state mx-auto max-w-xl space-y-2">
            <h1 class="text-2xl font-semibold">This format has no reader</h1>
            <p>
              <a href={"/works/#{@book["id"]}"} aria-label="Back to the book" class="link">
                Back to the book
              </a>
              ·
              <a
                href={"/files/#{URI.encode(@file["id"], &URI.char_unreserved?/1)}?download=true"}
                aria-label={"Download #{@file["name"]}"}
                class="link"
              >
                Download {@file["name"]}
              </a>
            </p>
          </section>
        <% :error -> %>
          <p role="alert" class="alert alert-error">{@error}</p>
        <% :missing -> %>
          <section class="empty-state mx-auto max-w-xl space-y-2">
            <h1 class="text-2xl font-semibold">This file is not in the library</h1>
            <p><a href="/library" class="link">Back to the library</a></p>
          </section>
      <% end %>
    </Layouts.app>
    """
  end
end
