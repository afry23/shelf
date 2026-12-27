defmodule ShelfWebWeb.HighlightsLive do
  @moduledoc "A few highlights that come back today (the server decides which; the same day gives the same ones), and the export of all notes."
  use ShelfWebWeb, :live_view

  alias ShelfWeb.{Format, Markdown, Rpc}
  alias ShelfWebWeb.Notes

  @impl true
  def mount(_params, _session, socket) do
    socket = assign(socket, page_title: "Highlights", result: nil, error: nil)

    case Rpc.call("annotations.resurface", %{}) do
      {:ok, result} -> {:ok, assign(socket, result: result)}
      {:error, {kind, message}} -> {:ok, assign(socket, error: Format.error_text(kind, message))}
    end
  end

  defp place(nil), do: nil
  defp place(text), do: String.capitalize(text)

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="mx-auto max-w-2xl space-y-4">
        <h1 class="text-2xl font-semibold">Highlights</h1>
        <p :if={@error} role="alert" class="alert alert-error">{@error}</p>

        <%= if @result do %>
          <%= if @result["highlights"] == [] do %>
            <section class="empty-state">
              <h2 class="text-lg font-semibold">No highlights yet</h2>
              <p class="opacity-70">
                Select text in the reader and choose a color. A few of your highlights come back here each day.
              </p>
            </section>
          <% else %>
            <p class="opacity-70">From your reading, for {@result["date"]}.</p>
            <ul aria-label="Highlights" class="grid gap-4">
              <li :for={item <- @result["highlights"]}>
                <figure class="grid gap-1">
                  <blockquote
                    data-color={item["color"]}
                    class="border-l-4 pl-3 font-serif"
                    style={"border-color: #{Notes.colors()[item["color"] || "yellow"]}"}
                  >
                    {item["quote"]}
                  </blockquote>
                  <div :if={item["note"]} class="prose prose-sm max-w-none">
                    {Markdown.note(item["note"])}
                  </div>
                  <figcaption class="text-sm">
                    <a
                      href={Format.read_link(item["file"], item["locator"])}
                      aria-label={item["title"]}
                      class="link"
                    >
                      {item["title"]}{if place(item["place"]), do: ", " <> place(item["place"])}
                    </a>
                    <span :if={item["authors"] != []} class="opacity-70">
                      · {Format.author_line(item["authors"])}
                    </span>
                  </figcaption>
                </figure>
              </li>
            </ul>
          <% end %>
        <% end %>

        <section class="space-y-1 border-t border-base-300 pt-4">
          <h2 class="text-lg font-semibold">Export</h2>
          <p class="opacity-70">All highlights and notes of the library, to take to other tools.</p>
          <p>
            <a href="/tools/notes-export?format=markdown" aria-label="Export Markdown" class="link">Markdown</a>
            <span class="opacity-70"> (works with a cite key, for example for Obsidian)</span>
          </p>
          <p>
            <a
              href="/tools/notes-export?format=readwise-csv"
              aria-label="Export Readwise CSV"
              class="link"
            >
              Readwise CSV
            </a>
            <span class="opacity-70"> (for the Readwise import)</span>
          </p>
        </section>
      </div>
    </Layouts.app>
    """
  end
end
