defmodule ShelfWebWeb.ToolsLive do
  @moduledoc """
  What the command line does besides browsing: the long runs as jobs (the page says which one started and leads to
  the jobs page), the short ones at once (the trash, the cite keys, a BibTeX file), and the download of all notes.
  """
  use ShelfWebWeb, :live_view

  import ShelfWebWeb.UploadComponents, only: [upload_zone: 1]

  alias ShelfWeb.{Cli, Format, Jobs}

  @jobs [
    {:reindex, "Rebuild the index from the files and the sidecars. Takes minutes."},
    {:reindex_metadata, "Rebuild only the metadata; a later scan reads the files."},
    {:embeddings,
     "Make the embeddings for semantic search that are missing. Can be stopped and resumed."},
    {:scan, "Update the index with the changes in the library folders."},
    {:covers, "Make the cover of every work that has none."},
    {:model_install,
     "Install the embedding model into the library, by download or from a folder."}
  ]

  @impl true
  def mount(_params, _session, socket) do
    socket =
      assign(socket,
        page_title: "Tools",
        jobs: @jobs,
        started: nil,
        error: nil,
        trash: nil,
        trash_confirm: false,
        trash_message: nil,
        cite_message: nil,
        import: %{},
        model_from: "",
        bib: nil,
        bib_error: nil,
        bib_overwrite: false
      )
      |> allow_upload(:bib, accept: :any, max_entries: 1, max_file_size: 50 * 1024 ** 2)

    {:ok, measure_trash(socket)}
  end

  @impl true
  def terminate(_reason, socket), do: forget_bib(socket.assigns[:bib])

  # -- jobs

  @impl true
  def handle_event("start", %{"kind" => kind}, socket) do
    kind = Enum.find(Jobs.kinds(), &(Atom.to_string(&1) == kind))
    opts = if kind == :model_install, do: [from: String.trim(socket.assigns.model_from)], else: []
    {:noreply, start_job(socket, kind, opts)}
  end

  def handle_event("import_change", params, socket),
    do: {:noreply, assign(socket, import: Map.take(params, ~w(path move as)))}

  def handle_event("import", params, socket) do
    opts = [path: params["path"], move: params["move"] == "true", as: params["as"]]

    {:noreply,
     socket |> assign(import: Map.take(params, ~w(path move as))) |> start_job(:import, opts)}
  end

  def handle_event("model_change", %{"from" => from}, socket),
    do: {:noreply, assign(socket, model_from: from)}

  # -- trash

  def handle_event("trash_ask", _params, socket),
    do: {:noreply, assign(socket, trash_confirm: true)}

  def handle_event("trash_cancel", _params, socket),
    do: {:noreply, assign(socket, trash_confirm: false)}

  def handle_event("trash_empty", _params, socket) do
    socket = assign(socket, trash_confirm: false)

    case Cli.run(["trash", "empty", "--yes"]) do
      {:ok, done} ->
        {:noreply,
         socket
         |> assign(
           trash_message: "Deleted #{trash_amount(done)} for good.",
           trash: %{"files" => 0, "bytes" => 0},
           error: nil
         )}

      {:error, {k, message}} ->
        {:noreply, assign(socket, error: Format.error_text(k, message))}
    end
  end

  # -- cite keys

  def handle_event("citekeys", _params, socket) do
    case Cli.run(["citekeys"]) do
      {:ok, %{"generated" => 0}} ->
        {:noreply, assign(socket, cite_message: "No works without a cite key.", error: nil)}

      {:ok, %{"generated" => n}} ->
        {:noreply,
         assign(socket,
           cite_message: "Generated #{Format.plural(n, "cite key", "cite keys")}.",
           error: nil
         )}

      {:error, {k, message}} ->
        {:noreply, assign(socket, error: Format.error_text(k, message))}
    end
  end

  # -- a BibTeX file: shown first, applied on a second step; the copy of the upload lives until then

  def handle_event("bib_cancel", %{"ref" => ref}, socket),
    do: {:noreply, cancel_upload(socket, :bib, ref)}

  def handle_event("bib_change", params, socket),
    do: {:noreply, assign(socket, bib_overwrite: params["overwrite"] == "true")}

  def handle_event("bib_preview", params, socket) do
    socket = assign(socket, bib_overwrite: params["overwrite"] == "true", bib_error: nil)

    results =
      consume_uploaded_entries(socket, :bib, fn %{path: path}, entry ->
        {:ok, keep_copy(path, entry.client_name)}
      end)

    case results do
      [] ->
        {:noreply, assign(socket, bib_error: "Choose a file first.")}

      [{:error, message}] ->
        {:noreply, assign(socket, bib_error: message)}

      [copy] when is_binary(copy) ->
        forget_bib(socket.assigns.bib)

        case Cli.run(["import-bib", copy]) do
          {:ok, result} ->
            {:noreply, assign(socket, bib: %{copy: copy, result: result}, bib_error: nil)}

          {:error, {k, message}} ->
            File.rm_rf(Path.dirname(copy))
            {:noreply, assign(socket, bib: nil, bib_error: Format.error_text(k, message))}
        end
    end
  end

  def handle_event("bib_apply", _params, %{assigns: %{bib: %{copy: copy}}} = socket) do
    args =
      ["import-bib", "--apply"] ++
        if(socket.assigns.bib_overwrite, do: ["--overwrite"], else: []) ++ [copy]

    case Cli.run(args) do
      {:ok, result} ->
        forget_bib(socket.assigns.bib)

        {:noreply,
         assign(socket,
           bib: %{copy: nil, result: result},
           bib_error: nil
         )}

      {:error, {k, message}} ->
        {:noreply, assign(socket, bib_error: Format.error_text(k, message))}
    end
  end

  def handle_event("bib_apply", _params, socket), do: {:noreply, socket}

  def handle_event("bib_cancel", _params, socket) do
    forget_bib(socket.assigns.bib)
    {:noreply, assign(socket, bib: nil, bib_error: nil)}
  end

  # -- helpers

  defp start_job(socket, kind, opts) do
    case Jobs.start(kind, opts) do
      {:ok, _id} ->
        assign(socket, started: "Started #{Jobs.kind(kind).label}.", error: nil)

      {:error, {k, message}} ->
        assign(socket, started: nil, error: Format.error_text(k, message))
    end
  end

  defp measure_trash(socket) do
    case Cli.run(["trash", "empty"]) do
      {:ok, trash} -> assign(socket, trash: trash)
      {:error, _} -> assign(socket, trash: nil)
    end
  end

  defp trash_amount(t),
    do: "#{Format.plural(t["files"], "file", "files")} (#{Format.bytes(t["bytes"])})"

  # The upload goes to a folder that stays until the file is applied or the page is left.
  defp keep_copy(path, client_name) do
    dir = Path.join(System.tmp_dir!(), "shelf_web_upload_#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    copy = Path.join(dir, Path.basename(client_name))

    if String.downcase(Path.extname(client_name)) == ".bib" do
      File.cp!(path, copy)
      copy
    else
      File.rm_rf(dir)
      {:error, "#{client_name} is not a BibTeX file (.bib)"}
    end
  end

  defp forget_bib(%{copy: copy}) when is_binary(copy), do: File.rm_rf(Path.dirname(copy))
  defp forget_bib(_), do: :ok

  defp change_text(%{"action" => "fill"} = c), do: "+ #{c["field"]}: #{c["bib"]}"
  defp change_text(%{"action" => "overwrite"} = c), do: "~ #{c["field"]}: #{c["bib"]}"
  defp change_text(c), do: "= #{c["field"]} (kept, bib: #{c["bib"]})"

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="mx-auto max-w-3xl space-y-6">
        <h1 class="text-2xl font-semibold">Tools</h1>

        <p :if={@started} role="status" class="border-l-4 border-primary bg-base-200 p-2">
          {@started} <a href="/jobs" aria-label="Open the jobs" class="link">Open the jobs</a>.
        </p>
        <p :if={@error} role="alert" class="alert alert-error">{@error}</p>

        <section class="panel space-y-3 p-5">
          <h2 class="text-xl font-semibold">Long runs</h2>
          <p class="opacity-70">They run in the background; their progress is on the jobs page.</p>
          <ul class="divide-y divide-base-300">
            <li
              :for={{kind, text} <- @jobs}
              class="grid items-center gap-x-4 gap-y-1 py-2 sm:grid-cols-[12rem_1fr]"
            >
              <button
                type="button"
                class="btn btn-sm justify-self-start"
                phx-click="start"
                phx-value-kind={kind}
                aria-label={"Start #{Jobs.kind(kind).label}"}
              >
                {Jobs.kind(kind).label}
              </button>
              <span class="text-sm opacity-70">{text}</span>
            </li>
          </ul>
          <form id="model-form" phx-change="model_change" class="flex items-end gap-2">
            <label class="grid flex-1 gap-1 text-sm">
              Folder with the model files (empty: download)
              <input
                type="text"
                name="from"
                value={@model_from}
                autocomplete="off"
                class="input input-bordered input-sm"
              />
            </label>
          </form>
        </section>

        <section class="panel space-y-3 p-5">
          <h2 class="text-xl font-semibold">Import from a path on the server</h2>
          <form
            id="import-form"
            phx-change="import_change"
            phx-submit="import"
            class="grid gap-3 sm:grid-cols-2"
          >
            <label class="grid gap-1 sm:col-span-2">
              Path of a file or folder
              <input
                type="text"
                name="path"
                value={@import["path"]}
                autocomplete="off"
                class="input input-bordered input-sm"
              />
            </label>
            <label class="grid gap-1">
              The files are
              <select name="as" class="select select-bordered select-sm">
                <option
                  :for={
                    {v, l} <- [
                      {"book", "Books"},
                      {"paper", "Papers"},
                      {"article", "Articles (Markdown)"}
                    ]
                  }
                  value={v}
                  selected={@import["as"] == v}
                >
                  {l}
                </option>
              </select>
            </label>
            <label class="flex items-center gap-2 self-end">
              <input type="hidden" name="move" value="false" />
              <input
                type="checkbox"
                name="move"
                value="true"
                checked={@import["move"] == "true"}
                class="checkbox checkbox-sm"
              /> Move the files (delete the source after the copy was checked)
            </label>
            <div class="sm:col-span-2">
              <button type="submit" class="btn btn-sm btn-primary" aria-label="Start Import">Import</button>
            </div>
          </form>
        </section>

        <section class="panel space-y-3 p-5">
          <h2 class="text-xl font-semibold">Trash</h2>
          <%= cond do %>
            <% @trash_message -> %>
              <p role="status">{@trash_message}</p>
            <% @trash == nil -> %>
              <p class="opacity-70">The trash could not be measured.</p>
            <% @trash["files"] == 0 -> %>
              <p>The trash is empty.</p>
            <% true -> %>
              <p>The trash holds {trash_amount(@trash)}.</p>
              <div class="flex gap-2">
                <%= if @trash_confirm do %>
                  <button
                    type="button"
                    class="btn btn-sm btn-error"
                    phx-click="trash_empty"
                    aria-label="Confirm emptying the trash"
                  >
                    Confirm: delete {Format.plural(@trash["files"], "file", "files")} for good
                  </button>
                  <button
                    type="button"
                    class="btn btn-sm"
                    phx-click="trash_cancel"
                    aria-label="Cancel emptying the trash"
                  >
                    Cancel
                  </button>
                <% else %>
                  <button
                    type="button"
                    class="btn btn-sm"
                    phx-click="trash_ask"
                    aria-label="Empty the trash"
                  >
                    Empty the trash
                  </button>
                <% end %>
              </div>
          <% end %>
        </section>

        <section class="panel space-y-3 p-5">
          <h2 class="text-xl font-semibold">Cite keys</h2>
          <p class="opacity-70">
            Surname, year and the first word of the title, for every work without a cite key.
          </p>
          <button
            type="button"
            class="btn btn-sm"
            phx-click="citekeys"
            aria-label="Generate cite keys"
          >
            Generate cite keys
          </button>
          <p :if={@cite_message} role="status">{@cite_message}</p>
        </section>

        <section class="panel space-y-3 p-5">
          <h2 class="text-xl font-semibold">BibTeX file</h2>
          <p class="opacity-70">
            Takes over DOIs, venues and cite keys into the works that match the entries. The changes are shown first.
          </p>
          <form id="bib-form" phx-change="bib_change" phx-submit="bib_preview" class="grid gap-2">
            <.upload_zone
              upload={@uploads.bib}
              label="BibTeX file"
              hint="A .bib file."
              cancel_event="bib_cancel"
            />
            <label class="flex items-center gap-2">
              <input type="hidden" name="overwrite" value="false" />
              <input
                type="checkbox"
                name="overwrite"
                value="true"
                checked={@bib_overwrite}
                class="checkbox checkbox-sm"
              /> Values and cite keys of the file replace those of the works
            </label>
            <div>
              <button type="submit" class="btn btn-sm" aria-label="Preview the BibTeX file">Preview</button>
            </div>
          </form>
          <p :if={@bib_error} role="alert" class="alert alert-error">{@bib_error}</p>

          <div :if={@bib} class="space-y-2">
            <p>{@bib.result["matched"]} of {@bib.result["entries"]} entries matched</p>
            <ul aria-label="Entries" class="text-sm">
              <li :for={r <- @bib.result["results"]} class="border-t border-base-300 py-1">
                <%= if r["id"] do %>
                  <span class="font-mono">{r["key"]}</span>
                  →
                  <a href={"/works/#{r["id"]}"} aria-label={r["title"] || r["id"]} class="link">{r[
                    "title"
                  ] || r["id"]}</a>
                  <span class="opacity-70">(matched by {r["match"]})</span>
                  <span :for={c <- r["changes"]} class="block pl-4">{change_text(c)}</span>
                <% else %>
                  <span class="font-mono">{r["key"]}</span>
                  <span class="opacity-70">{r["problem"]}</span>
                <% end %>
              </li>
            </ul>
            <%= if @bib.result["applied"] do %>
              <p role="status">Changed {Format.plural(@bib.result["written"], "work", "works")}.</p>
            <% else %>
              <div :if={@bib.result["written"] > 0} class="flex gap-2">
                <button
                  type="button"
                  class="btn btn-sm btn-primary"
                  phx-click="bib_apply"
                  aria-label="Apply the BibTeX file"
                >
                  Apply to {Format.plural(@bib.result["written"], "work", "works")}
                </button>
                <button
                  type="button"
                  class="btn btn-sm"
                  phx-click="bib_cancel"
                  aria-label="Cancel the BibTeX file"
                >
                  Cancel
                </button>
              </div>
              <p :if={@bib.result["written"] == 0} class="opacity-70">Nothing would change.</p>
            <% end %>
          </div>
        </section>

        <section class="panel space-y-3 p-5">
          <h2 class="text-xl font-semibold">Notes of all works</h2>
          <p class="opacity-70">The highlights and notes of every work, as a download.</p>
          <p class="flex gap-4">
            <a
              href="/tools/notes-export?format=markdown"
              aria-label="Download notes (Markdown)"
              class="link"
            >
              Markdown
            </a>
            <a
              href="/tools/notes-export?format=readwise-csv"
              aria-label="Download notes (Readwise CSV)"
              class="link"
            >
              Readwise CSV
            </a>
          </p>
        </section>
      </div>
    </Layouts.app>
    """
  end
end
