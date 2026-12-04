defmodule ShelfWebWeb.TrashLive do
  @moduledoc """
  What is in the trash, grouped by the deletion that put it there, the newest first (F-APP-20). One click takes a deletion
  back, whatever came after it; shelf checks that no file is overwritten and reports what it kept.
  """
  use ShelfWebWeb, :live_view

  alias ShelfWeb.{Format, Rpc}

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(page_title: "Trash", trash: nil, error: nil, message: nil, notes: [])
     |> load()}
  end

  defp load(socket) do
    case Rpc.call("trash.list", %{}) do
      {:ok, trash} ->
        assign(socket, trash: trash)

      {:error, {kind, message}} ->
        assign(socket, trash: nil, error: Format.error_text(kind, message))
    end
  end

  @impl true
  def handle_event("restore", %{"id" => id}, socket) do
    case Rpc.call("trash.restore", %{"id" => id}, timeout: 600_000) do
      {:ok, done} ->
        n = done["reverted"]

        {:noreply,
         socket
         |> assign(
           message:
             "Restored the #{done["label"]} run: #{n} #{if n == 1, do: "file is", else: "files are"} back.",
           notes: for(s <- done["skipped"], do: "Kept #{shown(s["path"])}: #{s["reason"]}"),
           error: nil
         )
         |> load()}

      {:error, {kind, message}} ->
        {:noreply,
         assign(socket, error: Format.error_text(kind, message), message: nil, notes: [])}
    end
  end

  # A skipped path is the place in the trash (`.shelf/trash/<id>/<path>`); the path of the library is what counts.
  defp shown(path), do: Regex.replace(~r{^\.shelf/trash/[^/]+/}, path, "")

  defp when_text(at) do
    case DateTime.from_iso8601(at) do
      {:ok, dt, _} -> Calendar.strftime(dt, "%Y-%m-%d %H:%M UTC")
      _ -> at
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="mx-auto max-w-5xl space-y-4">
        <h1 class="text-2xl font-semibold">Trash</h1>

        <div :if={@message} role="status" class="border-l-4 border-primary bg-base-200 p-2">
          <p>{@message}</p>
          <p :for={note <- @notes} class="text-sm opacity-70">{note}</p>
        </div>
        <p :if={@error} role="alert" class="alert alert-error">{@error}</p>

        <%= if @trash do %>
          <%= if @trash["runs"] == [] do %>
            <p class="empty-state">The trash is empty.</p>
          <% else %>
            <p class="opacity-70">
              {Format.plural(@trash["files"], "file", "files")} ({Format.bytes(@trash["bytes"])}). Emptying the
              trash for good is on the <a href="/tools" class="link">Tools</a> page.
            </p>
            <ul aria-label="Deletions" class="space-y-3">
              <li :for={run <- @trash["runs"]} class="rounded border border-base-300 p-3">
                <div class="flex flex-wrap items-baseline justify-between gap-2">
                  <p>
                    <strong>{if run["label"] == "", do: "unknown", else: run["label"]}</strong>
                    <span class="opacity-70">
                      {when_text(run["at"])} · {Format.plural(length(run["files"]), "file", "files")} ({Format.bytes(
                        run["bytes"]
                      )})
                    </span>
                  </p>
                  <button
                    :if={run["restorable"]}
                    type="button"
                    class="btn btn-sm"
                    phx-click="restore"
                    phx-value-id={run["id"]}
                    aria-label={"Restore #{run["id"]}"}
                  >
                    Restore
                  </button>
                  <span :if={!run["restorable"]} class="text-sm opacity-70">cannot be restored</span>
                </div>
                <ul class="mt-1 text-sm">
                  <li :for={file <- run["files"]} class="break-all">{file}</li>
                </ul>
              </li>
            </ul>
          <% end %>
        <% end %>
      </div>
    </Layouts.app>
    """
  end
end
