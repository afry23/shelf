defmodule ShelfWebWeb.DuplicatesLive do
  @moduledoc """
  Files that are the same, and works that probably are one book. A file is kept, trashed or split off after a
  second click; the probable pairs are only shown, nothing is removed unless a person merges.
  """
  use ShelfWebWeb, :live_view

  alias ShelfWeb.{Format, Rpc}

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(
       page_title: "Duplicates",
       list: nil,
       probable: nil,
       error: nil,
       message: nil,
       follow: nil,
       pending: nil
     )
     |> load()}
  end

  defp load(socket) do
    case Rpc.call("duplicates.list", %{}) do
      {:ok, list} ->
        probable =
          case Rpc.call("duplicates.probable", %{}) do
            {:ok, probable} -> probable
            _ -> nil
          end

        assign(socket, list: list, probable: probable, error: nil)

      {:error, {kind, message}} ->
        assign(socket, error: Format.error_text(kind, message))
    end
  end

  @impl true
  def handle_event("ask", %{"action" => action, "id" => id}, socket),
    do: {:noreply, assign(socket, pending: {action, id})}

  def handle_event("cancel", _params, socket), do: {:noreply, assign(socket, pending: nil)}

  def handle_event("run", %{"action" => action, "id" => file_id}, socket)
      when action in ["keep", "trash", "ignore"] do
    socket = reset(socket)

    case Rpc.call("duplicates." <> action, %{"fileId" => file_id}) do
      {:ok, done} ->
        {message, follow} =
          if action == "ignore",
            do: {"Marked as not duplicates.", nil},
            else: {trashed_text(done), :undo}

        {:noreply, socket |> assign(message: message, follow: follow) |> load()}

      {:error, {kind, message}} ->
        {:noreply, assign(socket, error: Format.error_text(kind, message))}
    end
  end

  def handle_event("split", %{"id" => file_id}, socket) do
    socket = reset(socket)

    case Rpc.call("files.split", %{"id" => file_id}) do
      {:ok, done} ->
        {:noreply,
         socket
         |> assign(
           message: "Split #{done["file"]} off into a work of its own.",
           follow: {:split, done["newWork"]}
         )
         |> load()}

      {:error, {kind, message}} ->
        {:noreply, assign(socket, error: Format.error_text(kind, message))}
    end
  end

  def handle_event("merge", %{"keep" => keep, "other" => other}, socket) do
    socket = reset(socket)
    {keep_title, other_title} = {title(socket, keep), title(socket, other)}

    case Rpc.call("works.merge", %{"id" => keep, "from" => other}) do
      {:ok, done} ->
        message =
          "Merged #{other_title} into #{keep_title}: #{Format.plural(done["movedFiles"], "file", "files")} moved."

        {:noreply, socket |> assign(message: message, follow: {:merged, done["id"]}) |> load()}

      {:error, {kind, message}} ->
        {:noreply, assign(socket, error: Format.error_text(kind, message))}
    end
  end

  def handle_event("not_duplicates", %{"a" => a, "b" => b}, socket) do
    socket = reset(socket)

    case Rpc.call("duplicates.ignoreProbable", %{"a" => a, "b" => b}) do
      {:ok, _} ->
        {:noreply, socket |> assign(message: "Marked as not duplicates.") |> load()}

      {:error, {kind, message}} ->
        {:noreply, assign(socket, error: Format.error_text(kind, message))}
    end
  end

  defp reset(socket), do: assign(socket, pending: nil, message: nil, follow: nil, error: nil)

  defp title(socket, id) do
    pairs = (socket.assigns.probable || %{})["pairs"] || []

    Enum.find_value(pairs, id, fn pair ->
      Enum.find_value([pair["a"], pair["b"]], &(&1["id"] == id && &1["title"]))
    end)
  end

  defp trashed_text(done) do
    removed = done["worksRemoved"] || []

    "Moved #{Format.plural(done["trashed"], "file", "files")} to the trash." <>
      if removed == [],
        do: "",
        else:
          " #{Format.plural(length(removed), "work", "works")} #{if length(removed) == 1, do: "was", else: "were"} removed."
  end

  defp reason(pair) do
    [
      pair["hamming"] && "Same text (distance #{pair["hamming"]})",
      pair["cosine"] &&
        "Similar meaning (#{:erlang.float_to_binary(pair["cosine"] / 1, decimals: 2)})"
    ]
    |> Enum.filter(& &1)
    |> Enum.join(", ")
  end

  attr :pending, :any, required: true
  attr :action, :string, required: true
  attr :id, :string, required: true
  attr :label, :string, required: true
  attr :name, :string, required: true
  attr :primary, :boolean, default: false
  attr :event, :string, default: "run"

  defp ask_button(assigns) do
    ~H"""
    <%= if @pending == {@action, @id} do %>
      <button
        type="button"
        class="btn btn-sm btn-error"
        phx-click={@event}
        phx-value-action={@action}
        phx-value-id={@id}
        aria-label={"Confirm #{@action}"}
      >
        Confirm
      </button>
      <button type="button" class="btn btn-sm" phx-click="cancel" aria-label="Cancel">Cancel</button>
    <% else %>
      <button
        type="button"
        class={["btn btn-sm", @primary && "btn-primary"]}
        phx-click="ask"
        phx-value-action={@action}
        phx-value-id={@id}
        aria-label={"#{@label}: #{@name}"}
      >
        {@label}
      </button>
    <% end %>
    """
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="mx-auto max-w-4xl space-y-4">
        <h1 class="text-2xl font-semibold">Duplicates</h1>

        <p :if={@message} role="status" class="border-l-4 border-primary bg-base-200 p-2">
          {@message}
          <%= case @follow do %>
            <% {:split, id} -> %>
              This cannot be undone.
              <a href={"/works/#{id}"} aria-label="Open the new work" class="link">Open the new work</a>
              to correct its title.
            <% {:merged, id} -> %>
              This cannot be undone. <a
                href={"/works/#{id}"}
                aria-label="Open the merged work"
                class="link"
              >Open the merged work</a>.
            <% :undo -> %>
              Undo with <code>shelf undo</code>.
            <% _ -> %>
          <% end %>
        </p>
        <p :if={@error} role="alert" class="alert alert-error">{@error}</p>

        <%= if @list do %>
          <section
            :if={@list["total"] == 0 and (@probable == nil or @probable["total"] == 0)}
            class="empty-state"
          >
            <h2 class="text-lg font-semibold">No duplicates</h2>
            <p class="opacity-70">Every file in the library is a book of its own.</p>
          </section>

          <p :if={@list["total"] > 0} role="status" class="opacity-70">
            {Format.plural(@list["total"], "group", "groups")} of duplicates
          </p>
          <section :for={group <- @list["groups"]} class="space-y-2">
            <h2 class="text-lg font-semibold">
              {if group["kind"] == "identical",
                do: "Identical files",
                else: "Different files of one book"}
            </h2>
            <p class="opacity-70">
              {if group["kind"] == "identical",
                do: "These files have the same content.",
                else: "These are different #{group["format"]} files of one book."}
            </p>
            <div class="grid gap-4 sm:grid-cols-2">
              <article
                :for={{file, position} <- Enum.with_index(group["files"])}
                aria-label={file["name"]}
                class="grid gap-1 rounded border border-base-300 p-4"
              >
                <h3 class="font-semibold">
                  <a href={"/works/#{file["workId"]}"} class="link">{file["title"]}</a>
                </h3>
                <p class="text-sm opacity-70 break-all">{file["path"]}</p>
                <dl class="text-sm">
                  <div class="flex gap-2">
                    <dt class="opacity-70">Size</dt><dd>{Format.bytes(file["sizeBytes"])}</dd>
                  </div>
                  <div :if={file["pages"]} class="flex gap-2">
                    <dt class="opacity-70">Pages</dt><dd>{file["pages"]}</dd>
                  </div>
                  <div :if={file["completeness"]} class="flex gap-2">
                    <dt class="opacity-70">Details</dt><dd>{file["completeness"]} of 8</dd>
                  </div>
                </dl>
                <p :if={position == group["keep"]} class="font-semibold">Suggested to keep</p>
                <div class="flex flex-wrap gap-2">
                  <.ask_button
                    pending={@pending}
                    action="keep"
                    id={file["id"]}
                    label="Keep this file"
                    name={file["name"]}
                    primary={position == group["keep"]}
                  />
                  <.ask_button
                    pending={@pending}
                    action="trash"
                    id={file["id"]}
                    label="Move to trash"
                    name={file["name"]}
                  />
                  <.ask_button
                    :if={group["kind"] == "same-format"}
                    pending={@pending}
                    action="split"
                    id={file["id"]}
                    label="Split into own work"
                    name={file["name"]}
                    event="split"
                  />
                </div>
              </article>
            </div>
            <button
              type="button"
              class="btn btn-sm"
              phx-click="run"
              phx-value-action="ignore"
              phx-value-id={hd(group["files"])["id"]}
              aria-label={"Not duplicates: #{hd(group["files"])["name"]}"}
            >
              These are not duplicates
            </button>
          </section>

          <section :if={@probable && @probable["total"] > 0} class="space-y-2">
            <h2 class="text-lg font-semibold">Probable duplicates</h2>
            <p role="status" class="opacity-70">
              {Format.plural(@probable["total"], "pair", "pairs")} of works that probably are one book. Nothing here is removed: have a look and say when they are not.
            </p>
            <div :for={pair <- @probable["pairs"]} class="space-y-2 border-t border-base-300 pt-2">
              <p class="text-sm opacity-70">{reason(pair)}</p>
              <div class="grid gap-4 sm:grid-cols-2">
                <article
                  :for={{work, other} <- [{pair["a"], pair["b"]}, {pair["b"], pair["a"]}]}
                  aria-label={work["title"]}
                  class="grid gap-1 rounded border border-base-300 p-4"
                >
                  <h3 class="font-semibold">
                    <a href={"/works/#{work["id"]}"} aria-label={work["title"]} class="link">{work[
                      "title"
                    ]}</a>
                  </h3>
                  <p :if={work["authors"] != []} class="opacity-70">
                    {Format.author_line(work["authors"])}
                  </p>
                  <p class="text-sm opacity-70 break-all">{work["folder"]}</p>
                  <div class="flex flex-wrap items-center gap-2">
                    <%= if @pending == {"merge", work["id"]} do %>
                      <p class="text-sm opacity-70">
                        Merge the other work into this one? A merge cannot be undone with shelf undo.
                      </p>
                      <button
                        type="button"
                        class="btn btn-sm btn-error"
                        phx-click="merge"
                        phx-value-keep={work["id"]}
                        phx-value-other={other["id"]}
                        aria-label="Confirm merge"
                      >
                        Confirm
                      </button>
                      <button type="button" class="btn btn-sm" phx-click="cancel" aria-label="Cancel">Cancel</button>
                    <% else %>
                      <button
                        type="button"
                        class="btn btn-sm"
                        phx-click="ask"
                        phx-value-action="merge"
                        phx-value-id={work["id"]}
                        aria-label={"Merge the other into: #{work["title"]}"}
                      >
                        Merge the other into this one
                      </button>
                    <% end %>
                  </div>
                </article>
              </div>
              <button
                type="button"
                class="btn btn-sm"
                phx-click="not_duplicates"
                phx-value-a={pair["a"]["id"]}
                phx-value-b={pair["b"]["id"]}
                aria-label="Not a duplicate"
              >
                Not a duplicate
              </button>
            </div>
          </section>
        <% end %>
      </div>
    </Layouts.app>
    """
  end
end
