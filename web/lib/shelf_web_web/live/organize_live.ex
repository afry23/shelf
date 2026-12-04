defmodule ShelfWebWeb.OrganizeLive do
  @moduledoc "Where a pattern would put the files; the move is asked for twice. The last change can be taken back."
  use ShelfWebWeb, :live_view

  alias ShelfWeb.{Format, Rpc}

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(
       page_title: "Organize",
       preview: nil,
       pattern: "",
       error: nil,
       message: nil,
       notes: [],
       confirming: false
     )
     |> load(nil)}
  end

  defp load(socket, pattern) do
    params = if pattern in [nil, ""], do: %{}, else: %{"pattern" => pattern}

    case Rpc.call("organize.preview", params, timeout: 120_000) do
      {:ok, preview} ->
        assign(socket, preview: preview, pattern: preview["pattern"], error: nil)

      {:error, {kind, message}} ->
        assign(socket, error: Format.error_text(kind, message))
    end
  end

  @impl true
  def handle_event("try", %{"pattern" => pattern}, socket),
    do: {:noreply, socket |> assign(confirming: false) |> load(String.trim(pattern))}

  def handle_event("ask", _params, socket), do: {:noreply, assign(socket, confirming: true)}
  def handle_event("cancel", _params, socket), do: {:noreply, assign(socket, confirming: false)}

  def handle_event("apply", _params, %{assigns: %{preview: %{"pattern" => pattern}}} = socket) do
    socket = assign(socket, confirming: false)

    case Rpc.call("organize.apply", %{"pattern" => pattern}, timeout: 600_000) do
      {:ok, done} ->
        {:noreply,
         socket
         |> assign(
           message:
             "Moved #{Format.plural(done["files"], "file", "files")} of #{Format.plural(done["works"], "work", "works")}.",
           notes:
             for(c <- done["collisions"], do: "Left in place: #{c["from"]} (#{c["reason"]})"),
           error: nil
         )
         |> load(pattern)}

      {:error, {kind, message}} ->
        {:noreply, assign(socket, error: Format.error_text(kind, message))}
    end
  end

  def handle_event("undo", _params, socket) do
    case Rpc.call("undo", %{}, timeout: 600_000) do
      {:ok, done} ->
        {:noreply,
         socket
         |> assign(
           message: "Reverted the last #{done["label"]} run.",
           notes: for(s <- done["skipped"], do: "Kept #{s["path"]}: #{s["reason"]}"),
           error: nil
         )
         |> load(socket.assigns.pattern)}

      {:error, {kind, message}} ->
        {:noreply, assign(socket, error: Format.error_text(kind, message))}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="mx-auto max-w-5xl space-y-4">
        <h1 class="text-2xl font-semibold">Organize</h1>

        <div :if={@message} role="status" class="border-l-4 border-primary bg-base-200 p-2">
          <p>{@message}</p>
          <p :for={note <- @notes} class="text-sm opacity-70">{note}</p>
        </div>
        <p :if={@error} role="alert" class="alert alert-error">{@error}</p>

        <%= if @preview do %>
          <form id="pattern-form" phx-submit="try" class="flex flex-wrap items-end gap-3">
            <label class="grid flex-1 gap-1">
              Pattern
              <input
                type="text"
                name="pattern"
                value={@pattern}
                autocomplete="off"
                spellcheck="false"
                class="input input-bordered input-sm w-full font-mono"
              />
            </label>
            <button type="submit" class="btn btn-sm">Preview</button>
          </form>

          <%= if @preview["files"] == 0 and @preview["collisions"] == [] do %>
            <section class="empty-state">
              <h2 class="text-lg font-semibold">Everything is where the pattern puts it</h2>
              <p class="opacity-70">
                {Format.plural(@preview["unchanged"], "file", "files")} already in place.
              </p>
            </section>
          <% else %>
            <p>
              {Format.plural(@preview["files"], "file", "files")} of {Format.plural(
                @preview["works"],
                "work",
                "works"
              )} would move{if @preview["unchanged"] > 0,
                do: "; #{Format.plural(@preview["unchanged"], "file", "files")} already in place"}.
            </p>
            <div class="flex gap-2">
              <%= if @confirming do %>
                <button
                  type="button"
                  class="btn btn-sm btn-error"
                  phx-click="apply"
                  aria-label="Confirm move"
                >
                  Confirm: move {Format.plural(@preview["files"], "file", "files")}
                </button>
                <button type="button" class="btn btn-sm" phx-click="cancel" aria-label="Cancel move">Cancel</button>
              <% else %>
                <button
                  type="button"
                  class="btn btn-sm btn-primary"
                  phx-click="ask"
                  disabled={@preview["files"] == 0}
                  aria-label="Move the files"
                >
                  Move the files
                </button>
              <% end %>
            </div>
            <p :if={@preview["truncated"]} class="opacity-70">
              The list shows the first {length(@preview["moves"])} moves; all of them are made.
            </p>
            <ul aria-label="Moves" class="panel px-4 text-sm [&>li:first-child]:border-t-0">
              <li :for={move <- @preview["moves"]} class="move border-t border-base-300 py-2">
                <span class="opacity-60">{move["from"]}</span>
                <span aria-hidden="true" class="text-primary">→</span>
                <span>{move["to"]}</span>
              </li>
            </ul>
            <section :if={@preview["collisions"] != []}>
              <h2 class="text-lg font-semibold">Left where they are</h2>
              <p class="opacity-70">The target is taken. Nothing is overwritten.</p>
              <ul
                aria-label="Collisions"
                class="panel mt-2 px-4 text-sm [&>li:first-child]:border-t-0"
              >
                <li :for={c <- @preview["collisions"]} class="move border-t border-base-300 py-2">
                  <span>{c["from"]}</span>
                  <span aria-hidden="true" class="text-error">→</span>
                  <span><span class="opacity-60">{c["to"]}</span>
                  <span class="badge badge-ghost badge-sm">{c["reason"]}</span></span>
                </li>
              </ul>
            </section>
          <% end %>

          <section :if={@preview["nextUndo"]} class="space-y-1 border-t border-base-300 pt-3">
            <h2 class="text-lg font-semibold">Undo</h2>
            <p class="opacity-70">
              The last change that can be taken back is a <strong>{@preview["nextUndo"]}</strong> run.
            </p>
            <button
              type="button"
              class="btn btn-sm"
              phx-click="undo"
              aria-label={"Undo #{@preview["nextUndo"]}"}
            >
              Undo {@preview["nextUndo"]}
            </button>
          </section>
        <% end %>
      </div>
    </Layouts.app>
    """
  end
end
