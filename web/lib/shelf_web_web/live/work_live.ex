defmodule ShelfWebWeb.WorkLive do
  @moduledoc """
  The page of a book: its details, the reading status, the rating, tags, editing, and tabs for the description, the
  contents and the files. Every change goes through shelf (`works.patch`, `works.setTags`, `readingList.*`) and the
  page reads the work again afterwards. The open tab is in the address (`?tab=files`).
  """
  use ShelfWebWeb, :live_view

  import ShelfWebWeb.BookComponents, only: [cover: 1]

  alias ShelfWeb.{Format, Rpc}

  @fields [
    {"title", "Title", true},
    {"subtitle", "Subtitle", true},
    {"language", "Language", false},
    {"year", "Year", false},
    {"publisher", "Publisher", false},
    {"edition", "Edition", false},
    {"citeKey", "Cite key", false},
    {"series", "Series", false},
    {"seriesIndex", "Series number", false},
    {"isbn", "ISBN", false}
  ]

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       page_title: "Book",
       book: nil,
       missing: false,
       load_error: nil,
       action_error: nil,
       editing: false,
       draft: %{},
       save_error: nil,
       offered: [],
       tab: nil
     )}
  end

  @impl true
  def handle_params(%{"id" => id} = params, _uri, socket) do
    socket =
      if socket.assigns[:id] == id and socket.assigns.book,
        do: socket,
        else: socket |> assign(id: id) |> load()

    {:noreply, assign(socket, tab: params["tab"])}
  end

  # -- loading

  defp load(socket) do
    id = socket.assigns.id

    case Rpc.call("works.get", %{"id" => id}) do
      {:ok, book} ->
        assign(socket,
          book: book,
          missing: false,
          load_error: nil,
          page_title: book["title"],
          offered: offered_tags(id, book)
        )

      {:error, {:not_found, _}} ->
        assign(socket, book: nil, missing: true, load_error: nil)

      {:error, {_, message}} ->
        assign(socket, book: nil, missing: false, load_error: message)
    end
  end

  defp reload(socket) do
    case Rpc.call("works.get", %{"id" => socket.assigns.id}) do
      {:ok, book} ->
        assign(socket,
          book: book,
          page_title: book["title"],
          offered: offered_tags(socket.assigns.id, book)
        )

      {:error, {_, message}} ->
        assign(socket, action_error: message)
    end
  end

  defp offered_tags(id, book) do
    case Rpc.call("works.tagSuggestions", %{"id" => id, "limit" => 8}) do
      {:ok, %{"suggestions" => list}} -> Enum.reject(list, &(&1["tag"] in book["tags"]))
      _ -> []
    end
  end

  # -- events

  @impl true
  def handle_event("status", %{"value" => status}, socket),
    do: {:noreply, patch(socket, %{"readStatus" => status})}

  def handle_event("rating", %{"stars" => stars}, socket) do
    stars = String.to_integer(stars)

    {:noreply,
     patch(socket, %{"rating" => if(socket.assigns.book["rating"] == stars, do: nil, else: stars)})}
  end

  def handle_event("reading_list", _params, socket) do
    book = socket.assigns.book
    method = if book["readingListAt"], do: "readingList.remove", else: "readingList.add"
    {:noreply, act(socket, method, %{"id" => book["id"]})}
  end

  def handle_event("add_tag", %{"tag" => tag}, socket) do
    case String.trim(tag) do
      "" -> {:noreply, socket}
      name -> {:noreply, set_tags(socket, socket.assigns.book["tags"] ++ [name])}
    end
  end

  def handle_event("remove_tag", %{"tag" => tag}, socket),
    do: {:noreply, set_tags(socket, List.delete(socket.assigns.book["tags"], tag))}

  def handle_event("suggest_tag", %{"tag" => tag}, socket),
    do: {:noreply, set_tags(socket, socket.assigns.book["tags"] ++ [tag])}

  def handle_event("edit", _params, socket) do
    {:noreply, assign(socket, editing: true, save_error: nil, draft: draft(socket.assigns.book))}
  end

  def handle_event("cancel", _params, socket),
    do: {:noreply, assign(socket, editing: false, save_error: nil)}

  def handle_event("draft", params, socket) do
    {:noreply,
     assign(socket, draft: Map.merge(socket.assigns.draft, Map.delete(params, "_target")))}
  end

  def handle_event("cite_key", _params, socket) do
    case Rpc.call("works.citeKeySuggest", %{"id" => socket.assigns.id}) do
      {:ok, %{"citeKey" => key}} when is_binary(key) ->
        {:noreply,
         assign(socket, draft: Map.put(socket.assigns.draft, "citeKey", key), save_error: nil)}

      {:ok, _} ->
        {:noreply,
         assign(socket, save_error: "No cite key can be built: the author is not known.")}

      {:error, {_, message}} ->
        {:noreply, assign(socket, save_error: message)}
    end
  end

  def handle_event("save", params, socket) do
    draft = Map.merge(socket.assigns.draft, Map.delete(params, "_target"))
    changes = changes(socket.assigns.book, draft)

    if changes == %{} do
      {:noreply, assign(socket, editing: false)}
    else
      case Rpc.call("works.patch", %{"id" => socket.assigns.id, "patch" => changes}) do
        {:ok, _} -> {:noreply, socket |> assign(editing: false, save_error: nil) |> reload()}
        {:error, {_, message}} -> {:noreply, assign(socket, draft: draft, save_error: message)}
      end
    end
  end

  def handle_event("tab", %{"tab" => tab}, socket),
    do: {:noreply, push_patch(socket, to: "/works/#{socket.assigns.id}?tab=#{tab}")}

  defp patch(socket, changes),
    do: act(socket, "works.patch", %{"id" => socket.assigns.id, "patch" => changes})

  defp set_tags(socket, tags),
    do: act(socket, "works.setTags", %{"id" => socket.assigns.id, "tags" => tags})

  defp act(socket, method, params) do
    case Rpc.call(method, params) do
      {:ok, _} -> socket |> assign(action_error: nil) |> reload()
      {:error, {_, message}} -> assign(socket, action_error: message)
    end
  end

  # -- the edit form

  defp draft(book) do
    %{
      "title" => book["title"],
      "subtitle" => book["subtitle"] || "",
      "language" => book["language"] || "",
      "year" => to_text(book["year"]),
      "publisher" => book["publisher"] || "",
      "edition" => book["edition"] || "",
      "citeKey" => book["citeKey"] || "",
      "series" => book["series"] || "",
      "seriesIndex" => to_text(book["seriesIndex"]),
      "isbn" => book["isbn13"] || "",
      "authors" => Enum.join(book["authors"], "\n"),
      "description" => book["description"] || ""
    }
  end

  defp to_text(nil), do: ""
  defp to_text(n) when is_float(n) and trunc(n) == n, do: Integer.to_string(trunc(n))
  defp to_text(n), do: to_string(n)

  # Only what changed. A number goes as a number, so that shelf checks its range; anything else as it is, so that
  # shelf says what is wrong.
  defp changes(book, draft) do
    text_changes =
      for {key, was} <- [
            {"subtitle", book["subtitle"]},
            {"language", book["language"]},
            {"publisher", book["publisher"]},
            {"series", book["series"]},
            {"edition", book["edition"]},
            {"citeKey", book["citeKey"]},
            {"isbn", book["isbn13"]},
            {"description", book["description"]}
          ],
          (was || "") != String.trim(draft[key] || ""),
          into: %{},
          do: {key, blank_to_nil(draft[key])}

    number_changes =
      for {key, was} <- [{"year", book["year"]}, {"seriesIndex", book["seriesIndex"]}],
          to_text(was) != String.trim(draft[key] || ""),
          into: %{},
          do: {key, as_number(draft[key])}

    title = if draft["title"] != book["title"], do: %{"title" => draft["title"]}, else: %{}

    authors =
      draft["authors"]
      |> String.split("\n")
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))

    authors = if authors != book["authors"], do: %{"authors" => authors}, else: %{}

    Enum.reduce([text_changes, number_changes, title, authors], %{}, &Map.merge/2)
  end

  defp blank_to_nil(text), do: if(String.trim(text || "") == "", do: nil, else: String.trim(text))

  defp as_number(text) do
    case String.trim(text || "") do
      "" -> nil
      t -> if t =~ ~r/^-?\d+(\.\d+)?$/, do: parse_number(t), else: t
    end
  end

  defp parse_number(t),
    do: if(String.contains?(t, "."), do: String.to_float(t), else: String.to_integer(t))

  # -- tabs

  defp tabs(book) do
    [
      if(book["description"], do: {"description", "Description"}),
      if(book["toc"] != [] and toc_file(book), do: {"contents", "Contents"}),
      {"files", "Files (#{length(book["files"])})"}
    ]
    |> Enum.reject(&is_nil/1)
  end

  defp active_tab(tabs, chosen) do
    if Enum.any?(tabs, fn {id, _} -> id == chosen end), do: chosen, else: elem(hd(tabs), 0)
  end

  defp read_file(book) do
    Enum.find(book["files"], &(&1["id"] == book["readFile"])) ||
      Enum.find(book["files"], &(&1["role"] == "book")) || List.first(book["files"])
  end

  # The contents belong to one file; its locations say which kind: epubcfi(...) for an EPUB, page=N for a PDF.
  defp toc_file(book) do
    files = book["files"]
    books = Enum.filter(files, &(&1["role"] == "book"))

    epub? =
      Enum.find_value(
        book["toc"],
        false,
        &(&1["location"] && String.starts_with?(&1["location"], "epubcfi("))
      )

    if epub?,
      do: Enum.find(books, &(&1["format"] == "epub")),
      else: Enum.find(books, &(&1["format"] == "pdf")) || List.first(books) || List.first(files)
  end

  defp resume_text("page=" <> n), do: "Page #{n}"
  defp resume_text(_), do: "Where you stopped"

  # -- the page

  @impl true
  def render(%{missing: true} = assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <section class="py-8">
        <h1 class="text-2xl font-semibold">This book is not in the library</h1>
        <p><a href="/library" class="link">Back to the library</a></p>
      </section>
    </Layouts.app>
    """
  end

  def render(%{book: nil} = assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <p :if={@load_error} role="alert" class="alert alert-error">{@load_error}</p>
    </Layouts.app>
    """
  end

  def render(assigns) do
    tabs = tabs(assigns.book)

    assigns =
      assign(assigns,
        tabs: tabs,
        active: active_tab(tabs, assigns.tab),
        read_file: read_file(assigns.book),
        fields: @fields,
        toc_file: toc_file(assigns.book)
      )

    ~H"""
    <Layouts.app flash={@flash}>
      <div class="grid gap-8 md:grid-cols-[13rem_minmax(0,1fr)]">
        <aside class="space-y-3">
          <.cover book={@book} />
          <div :if={@read_file}>
            <a
              href={Format.read_link(@read_file["id"])}
              aria-label={if @read_file["progress"], do: "Continue reading", else: "Read"}
              class="btn btn-primary w-full"
            >
              {if @read_file["progress"], do: "Continue reading", else: "Read"}
            </a>
            <p :if={@read_file["progress"]} class="mt-1 text-sm opacity-70">
              {resume_text(@read_file["progress"]["locator"])}
            </p>
          </div>
          <div class="join w-full" role="group" aria-label="Reading status">
            <button
              :for={
                {value, label} <- [{"unread", "Unread"}, {"reading", "Reading"}, {"read", "Finished"}]
              }
              type="button"
              phx-click="status"
              phx-value-value={value}
              aria-label={label}
              aria-pressed={to_string(@book["readStatus"] == value)}
              class={["btn btn-sm join-item flex-1", @book["readStatus"] == value && "btn-active"]}
            >{label}</button>
          </div>
          <button
            type="button"
            phx-click="reading_list"
            disabled={@book["readStatus"] == "read"}
            aria-label={
              if @book["readingListAt"], do: "On the reading list", else: "Add to reading list"
            }
            aria-pressed={to_string(@book["readingListAt"] != nil)}
            class="btn btn-sm w-full"
          >
            {if @book["readingListAt"], do: "On the reading list", else: "Add to reading list"}
          </button>
          <div role="group" aria-label="Rating" class="flex">
            <button
              :for={stars <- 1..5}
              type="button"
              phx-click="rating"
              phx-value-stars={stars}
              aria-label={if stars == 1, do: "1 star", else: "#{stars} stars"}
              aria-pressed={to_string(@book["rating"] == stars)}
              class={["text-2xl", (@book["rating"] || 0) >= stars && "text-warning"]}
            >★</button>
          </div>
        </aside>

        <div class="min-w-0 space-y-5">
          <header>
            <h1 class="text-2xl font-semibold">{@book["title"]}</h1>
            <p :if={@book["subtitle"]} class="text-lg opacity-80">{@book["subtitle"]}</p>
            <p>{Format.author_line(@book["authors"])}</p>
          </header>

          <p :if={@action_error} role="alert" class="alert alert-error">{@action_error}</p>

          <form
            :if={@editing}
            id="edit-form"
            phx-change="draft"
            phx-submit="save"
            class="grid gap-3 md:grid-cols-2"
          >
            <p :if={@save_error} role="alert" class="alert alert-error md:col-span-2">
              {@save_error}
            </p>
            <%= for {key, label, wide} <- @fields do %>
              <label class={["grid gap-1 text-sm", wide && "md:col-span-2"]}>
                <span>{label}</span>
                <input type="text" name={key} value={@draft[key]} class="input input-bordered w-full" />
              </label>
              <button
                :if={key == "citeKey"}
                type="button"
                phx-click="cite_key"
                aria-label="Generate cite key"
                class="btn btn-sm self-end"
              >Generate cite key</button>
            <% end %>
            <label class="grid gap-1 text-sm md:col-span-2">
              <span>Authors (one to a line)</span>
              <textarea name="authors" rows="3" class="textarea textarea-bordered w-full">{@draft["authors"]}</textarea>
            </label>
            <label class="grid gap-1 text-sm md:col-span-2">
              <span>Description</span>
              <textarea name="description" rows="5" class="textarea textarea-bordered w-full">{@draft["description"]}</textarea>
            </label>
            <div class="flex gap-2 md:col-span-2">
              <button type="submit" class="btn btn-primary" aria-label="Save">Save</button>
              <button type="button" phx-click="cancel" class="btn" aria-label="Cancel">Cancel</button>
            </div>
          </form>

          <div :if={!@editing} class="space-y-3">
            <dl class="grid grid-cols-[8rem_minmax(0,1fr)] gap-y-1">
              <.fact :if={@book["year"]} label="Year">{@book["year"]}</.fact>
              <.fact :if={@book["language"]} label="Language">{@book["language"]}</.fact>
              <.fact :if={@book["publisher"]} label="Publisher">{@book["publisher"]}</.fact>
              <.fact :if={@book["series"]} label="Series">
                {@book["series"]}{if @book["seriesIndex"], do: " #{to_text(@book["seriesIndex"])}"}
              </.fact>
              <.fact :if={@book["edition"]} label="Edition">{@book["edition"]}</.fact>
              <.fact :if={@book["citeKey"]} label="Cite key">{@book["citeKey"]}</.fact>
              <.fact :if={@book["isbn13"]} label="ISBN">{@book["isbn13"]}</.fact>
              <.fact label="Work ID">{@book["id"]}</.fact>
            </dl>
            <button type="button" phx-click="edit" aria-label="Edit details" class="btn btn-sm">Edit details</button>
          </div>

          <section>
            <h2 class="font-semibold">Tags</h2>
            <ul aria-label="Tags" class="my-2 flex flex-wrap gap-2">
              <li :for={tag <- @book["tags"]} class="badge badge-lg gap-1">
                <span>{tag}</span>
                <button
                  type="button"
                  phx-click="remove_tag"
                  phx-value-tag={tag}
                  aria-label={"Remove tag #{tag}"}
                >×</button>
              </li>
            </ul>
            <form id="tag-form" phx-submit="add_tag">
              <input
                type="text"
                name="tag"
                aria-label="Add a tag"
                placeholder="Add a tag"
                autocomplete="off"
                class="input input-bordered input-sm"
              />
            </form>
            <div :if={@offered != []} class="mt-2">
              <h3 class="text-sm opacity-70">Suggested tags</h3>
              <ul aria-label="Suggested tags" class="flex flex-wrap gap-2">
                <li :for={s <- @offered}>
                  <button
                    type="button"
                    phx-click="suggest_tag"
                    phx-value-tag={s["tag"]}
                    aria-label={"Add tag #{s["tag"]}"}
                    title={"In #{s["works"]} of the most similar books"}
                    class="btn btn-xs"
                  >+ {s["tag"]}</button>
                </li>
              </ul>
            </div>
          </section>

          <div>
            <div role="tablist" aria-label="The book" class="tabs tabs-border">
              <button
                :for={{id, label} <- @tabs}
                type="button"
                role="tab"
                id={"tab-#{id}"}
                aria-selected={to_string(id == @active)}
                phx-click="tab"
                phx-value-tab={id}
                class={["tab", id == @active && "tab-active"]}
              >{label}</button>
            </div>
            <div role="tabpanel" class="pt-4">
              <p :if={@active == "description"} class="whitespace-pre-line">{@book["description"]}</p>

              <nav :if={@active == "contents"} aria-label="Table of contents">
                <ol>
                  <li
                    :for={entry <- @book["toc"]}
                    style={"padding-left: #{max(entry["level"] - 1, 0) * 1.25}rem"}
                  >
                    <a
                      :if={entry["location"]}
                      href={Format.read_link(@toc_file["id"], entry["location"])}
                      aria-label={entry["title"]}
                      class="link"
                    >{entry["title"]}</a>
                    <span :if={!entry["location"]}>{entry["title"]}</span>
                  </li>
                </ol>
              </nav>

              <ul :if={@active == "files"} aria-label="Files" class="divide-y divide-base-300">
                <li :for={file <- @book["files"]} class="flex flex-wrap items-center gap-x-4 py-2">
                  <span class="font-medium">{file["name"]}</span>
                  <span class="opacity-70">{file["format"]}</span>
                  <span class="opacity-70">{Format.bytes(file["sizeBytes"])}</span>
                  <span :if={file["pages"]} class="opacity-70">{file["pages"]} pages</span>
                  <a
                    :if={file["role"] == "book"}
                    href={Format.read_link(file["id"])}
                    aria-label={"Read #{file["name"]}"}
                    class="link"
                  >Read</a>
                  <a
                    href={"/files/#{file["id"]}?download=true"}
                    aria-label={"Download #{file["name"]}"}
                    class="link"
                  >Download</a>
                </li>
              </ul>
            </div>
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end

  attr :label, :string, required: true
  slot :inner_block, required: true

  defp fact(assigns) do
    ~H"""
    <dt class="opacity-70">{@label}</dt>
    <dd>{render_slot(@inner_block)}</dd>
    """
  end
end
