defmodule ShelfWebWeb.ReviewLive do
  @moduledoc "What the import was not sure about. A merge is asked for twice: shelf undo cannot take it back."
  use ShelfWebWeb, :live_view

  alias ShelfWeb.{Format, Rpc}

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(page_title: "Review", list: nil, error: nil, message: nil, pending: nil)
     |> load()}
  end

  defp load(socket) do
    case Rpc.call("review.list", %{}) do
      {:ok, list} -> assign(socket, list: list, error: nil)
      {:error, {kind, message}} -> assign(socket, error: Format.error_text(kind, message))
    end
  end

  @impl true
  def handle_event("ask", %{"entry" => entry, "work" => work}, socket),
    do: {:noreply, assign(socket, pending: {entry, work})}

  def handle_event("cancel", _params, socket), do: {:noreply, assign(socket, pending: nil)}

  def handle_event("accept", %{"entry" => entry, "work" => work}, socket) do
    socket = assign(socket, pending: nil)

    case Rpc.call("review.accept", %{"id" => entry, "into" => work}) do
      {:ok, done} ->
        title = title_of(socket.assigns.list, entry, work)

        message =
          "Merged into #{title}: #{Format.plural(done["movedFiles"], "file", "files")} moved. A merge cannot be undone with shelf undo."

        {:noreply, socket |> assign(message: message) |> load()}

      {:error, {kind, message}} ->
        {:noreply, assign(socket, error: Format.error_text(kind, message))}
    end
  end

  def handle_event("dismiss", %{"entry" => entry}, socket) do
    kind = Enum.find_value(socket.assigns.list["entries"], &(&1["id"] == entry && &1["kind"]))

    case Rpc.call("review.dismiss", %{"id" => entry}) do
      {:ok, _} ->
        message =
          if kind == "grouping",
            do: "Kept apart. They are not suggested again.",
            else: "Dismissed."

        {:noreply, socket |> assign(message: message, pending: nil) |> load()}

      {:error, {kind, message}} ->
        {:noreply, assign(socket, error: Format.error_text(kind, message))}
    end
  end

  defp title_of(list, entry, work) do
    with %{"candidates" => candidates} <- Enum.find(list["entries"], &(&1["id"] == entry)),
         %{"title" => title} when is_binary(title) <- Enum.find(candidates, &(&1["work"] == work)) do
      title
    else
      _ -> work
    end
  end

  defp kind_label("grouping"), do: "May belong to another book"
  defp kind_label("extraction-error"), do: "Could not be read"
  defp kind_label(_), do: "Weak metadata"

  defp percent(confidence), do: "#{round(confidence * 100)} %"

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="mx-auto max-w-3xl space-y-4">
        <h1 class="text-2xl font-semibold">Review</h1>
        <p :if={@message} role="status" class="border-l-4 border-primary bg-base-200 p-2">
          {@message}
        </p>
        <p :if={@error} role="alert" class="alert alert-error">{@error}</p>

        <%= if @list do %>
          <%= if @list["total"] == 0 do %>
            <section class="empty-state">
              <h2 class="text-lg font-semibold">Nothing to review</h2>
              <p class="opacity-70">The import was sure about every file.</p>
            </section>
          <% else %>
            <p class="opacity-70">{Format.plural(@list["total"], "entry", "entries")} to decide.</p>
            <ul aria-label="Review" class="grid gap-4">
              <li :for={entry <- @list["entries"]}>
                <article class="review-entry panel grid gap-2 p-4" data-kind={entry["kind"]}>
                  <h2 class="text-lg font-semibold">{kind_label(entry["kind"])}</h2>
                  <p :if={entry["file"]} class="text-sm opacity-70 break-all">{entry["file"]}</p>
                  <%= if entry["kind"] == "grouping" and entry["work"] do %>
                    <p>
                      The file belongs to the book
                      <a
                        href={"/works/#{entry["work"]}"}
                        aria-label={entry["workTitle"] || entry["work"]}
                        class="link"
                      >
                        {entry["workTitle"] || entry["work"]}
                      </a>
                      . It may be another edition of one of these:
                    </p>
                    <ul>
                      <li
                        :for={c <- entry["candidates"]}
                        class="flex flex-wrap items-center gap-x-3 gap-y-1 border-t border-base-300 py-1"
                      >
                        <a
                          href={"/works/#{c["work"]}"}
                          aria-label={c["title"] || c["work"]}
                          class="link"
                        >
                          {c["title"] || c["work"]}
                        </a>
                        <span class="text-sm opacity-70">
                          {percent(c["confidence"])}{if c["signals"] != [],
                            do: ", " <> Enum.join(c["signals"], ", ")}
                        </span>
                        <%= if @pending == {entry["id"], c["work"]} do %>
                          <button
                            type="button"
                            class="btn btn-sm btn-error"
                            phx-click="accept"
                            phx-value-entry={entry["id"]}
                            phx-value-work={c["work"]}
                            aria-label="Confirm merge"
                          >
                            Confirm: merge into this book
                          </button>
                          <button
                            type="button"
                            class="btn btn-sm"
                            phx-click="cancel"
                            aria-label="Cancel merge"
                          >
                            Cancel
                          </button>
                        <% else %>
                          <button
                            type="button"
                            class="btn btn-sm"
                            phx-click="ask"
                            phx-value-entry={entry["id"]}
                            phx-value-work={c["work"]}
                            aria-label={"Merge into #{c["title"] || c["work"]}"}
                          >
                            Merge into this book
                          </button>
                        <% end %>
                      </li>
                    </ul>
                    <div>
                      <button
                        type="button"
                        class="btn btn-sm"
                        phx-click="dismiss"
                        phx-value-entry={entry["id"]}
                        aria-label={"Keep apart: #{entry["id"]}"}
                      >
                        Keep apart
                      </button>
                    </div>
                  <% else %>
                    <p>{entry["message"]}</p>
                    <div>
                      <button
                        type="button"
                        class="btn btn-sm"
                        phx-click="dismiss"
                        phx-value-entry={entry["id"]}
                        aria-label={"Dismiss: #{entry["id"]}"}
                      >
                        Dismiss
                      </button>
                    </div>
                  <% end %>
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
