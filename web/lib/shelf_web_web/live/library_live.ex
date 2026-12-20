defmodule ShelfWebWeb.LibraryLive do
  @moduledoc """
  The library as a shelf: covers or rows, filters (facets and chips), sort, paging and the page size.

  Everything that shapes the list is in the address (`q`, `sort`, `order`, `offset`, `limit`, `view`, `facetSort`),
  so a reload or a link keeps it. The view and the page size that a person chose are also handed to the browser to
  keep (the `Prefs` hook); they are used when the address names none. Order of precedence for the page size:
  address, browser, `[ui] page_size` of the config.
  """
  use ShelfWebWeb, :live_view

  import ShelfWebWeb.BookComponents, only: [cover: 1]
  import ShelfWebWeb.TagTree, only: [tag_tree: 1]
  import ShelfWebWeb.UploadComponents, only: [upload_zone: 1]

  alias ShelfWeb.{Query, Rpc, Settings}

  @max_limit 100
  @sort_fields [
    {"title", "Title"},
    {"author", "Author"},
    {"year", "Year"},
    {"added", "Date added"},
    {"updated", "Last changed"}
  ]

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       page_title: "Library",
       stored: %{view: nil, limit: nil},
       expanded: MapSet.new(),
       tag_tree: nil,
       open_tags: MapSet.new(),
       shown_tags: [],
       tag_action: nil,
       tag_error: nil,
       tag_merge: nil,
       list: nil,
       error: nil,
       select_mode: false,
       selected: MapSet.new(),
       bulk: nil,
       bulk_error: nil,
       topic_lists: [],
       topic_error: nil,
       notice: nil,
       saved: [],
       saved_error: nil,
       dialog: nil,
       dialog_error: nil,
       new_work: %{}
     )
     |> allow_upload(:file, accept: :any, max_entries: 1, max_file_size: 2 * 1024 ** 3)}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    socket =
      socket
      |> assign(
        q: params["q"] || "",
        sort: params["sort"] || "title",
        order: if(params["order"] == "desc", do: "desc", else: "asc"),
        offset: int(params["offset"], 0) |> max(0),
        limit_param: params["limit"] && int(params["limit"], nil),
        view_param: if(params["view"] in ["grid", "list"], do: params["view"]),
        facet_sort: params["facetSort"] || ""
      )

    {:noreply, socket |> open_selected() |> load() |> load_saved() |> load_tags()}
  end

  # The folders above a tag that was just chosen are opened; they can be closed again.
  defp open_selected(socket) do
    selected = Query.tag_values(socket.assigns.q)

    above =
      for tag <- selected -- socket.assigns.shown_tags,
          parts = String.split(tag, "/"),
          n <- 1..(length(parts) - 1)//1,
          do: parts |> Enum.take(n) |> Enum.join("/")

    assign(socket, shown_tags: selected, open_tags: Enum.into(above, socket.assigns.open_tags))
  end

  # A tree that cannot be read is no reason to hide the books.
  defp load_tags(socket) do
    case Rpc.call("tags.list", %{}) do
      {:ok, %{"tags" => n} = tree} when n > 0 -> assign(socket, tag_tree: tree)
      _ -> assign(socket, tag_tree: nil)
    end
  end

  # -- loading

  defp view(socket), do: socket.assigns.view_param || socket.assigns.stored.view || "grid"

  defp limit(%{assigns: a}) do
    (positive(a.limit_param) || positive(a.stored.limit) || Settings.page_size())
    |> min(@max_limit)
  end

  defp positive(n) when is_integer(n) and n > 0, do: n
  defp positive(_), do: nil

  defp load(socket) do
    a = socket.assigns

    params = %{
      "q" => a.q,
      "sort" => a.sort,
      "order" => a.order,
      "offset" => a.offset,
      "limit" => limit(socket),
      "facetSort" => a.facet_sort
    }

    case Rpc.call("works.browse", params) do
      {:ok, list} -> assign(socket, list: list, error: nil)
      {:error, {kind, message}} -> assign(socket, list: nil, error: error_text(kind, message))
    end
  end

  # A saved search that cannot be read is no reason to hide the books: the list is just empty.
  defp load_saved(socket) do
    case Rpc.call("savedSearches.list", %{}) do
      {:ok, %{"searches" => searches}} -> assign(socket, saved: searches)
      _ -> assign(socket, saved: [])
    end
  end

  defp error_text(kind, message), do: ShelfWeb.Format.error_text(kind, message)

  defp saved_link(query), do: "/library?q=" <> URI.encode_www_form(query)

  # -- events

  @impl true
  def handle_event("toggle", %{"field" => field, "choice" => value}, socket) do
    token = Query.filter_token(field, value)
    q = socket.assigns.q
    next = if Query.has?(q, token), do: Query.remove(q, token), else: Query.add(q, token)
    {:noreply, patch(socket, q: next, offset: nil)}
  end

  def handle_event("remove", %{"token" => token}, socket),
    do: {:noreply, patch(socket, q: Query.remove(socket.assigns.q, token), offset: nil)}

  # -- the tag tree

  def handle_event("tag_pick", %{"path" => path}, socket) do
    q = socket.assigns.q
    choice = if Query.tag_values(q) == [String.downcase(path)], do: nil, else: path
    {:noreply, patch(socket, q: Query.select_tag(q, choice), offset: nil)}
  end

  def handle_event("tag_all", _params, socket),
    do: {:noreply, patch(socket, q: Query.select_tag(socket.assigns.q, nil), offset: nil)}

  def handle_event("tag_untagged", _params, socket) do
    q = socket.assigns.q
    choice = if Query.untagged?(q), do: nil, else: :untagged
    {:noreply, patch(socket, q: Query.select_tag(q, choice), offset: nil)}
  end

  def handle_event("tag_open", %{"path" => path}, socket) do
    open = socket.assigns.open_tags
    lower = String.downcase(path)

    open =
      if opened?(open, path),
        do: MapSet.reject(open, &(String.downcase(&1) == lower)),
        else: MapSet.put(open, path)

    {:noreply,
     socket
     |> assign(open_tags: open)
     |> store_open_tags()}
  end

  def handle_event("tag_menu", %{"path" => path}, socket) do
    action = if socket.assigns.tag_action == {:menu, path}, do: nil, else: {:menu, path}
    {:noreply, assign(socket, tag_action: action, tag_error: nil, tag_merge: nil)}
  end

  def handle_event("tag_edit", %{"what" => what, "path" => path}, socket)
      when what in ["rename", "delete"],
      do: {:noreply, assign(socket, tag_action: {String.to_existing_atom(what), path})}

  def handle_event("tag_cancel", _params, socket),
    do: {:noreply, assign(socket, tag_action: nil, tag_error: nil, tag_merge: nil)}

  def handle_event(
        "tag_rename",
        %{"text" => text},
        %{assigns: %{tag_action: {:rename, from}}} = socket
      ) do
    to = String.trim(text)

    case Rpc.call("tags.rename", %{"from" => from, "to" => to}) do
      {:ok, done} ->
        {:noreply, tag_moved(socket, "Renamed", "to", done)}

      {:error, {kind, message}} ->
        # As in Bear, the name of another folder means: put the two together. shelf says when the name is in use.
        merge = if kind == :conflict and message =~ "already exists", do: to

        {:noreply, assign(socket, tag_error: error_text(kind, message), tag_merge: merge)}
    end
  end

  def handle_event(
        "tag_merge",
        _params,
        %{assigns: %{tag_action: {:rename, from}, tag_merge: into}} = socket
      )
      when into != nil do
    case Rpc.call("tags.merge", %{"from" => from, "into" => into}) do
      {:ok, done} ->
        {:noreply, tag_moved(socket, "Merged", "into", done)}

      {:error, {kind, message}} ->
        {:noreply, assign(socket, tag_error: error_text(kind, message))}
    end
  end

  def handle_event("tag_delete", _params, %{assigns: %{tag_action: {:delete, path}}} = socket) do
    case Rpc.call("tags.delete", %{"tag" => path}) do
      {:ok, done} ->
        notice =
          "Deleted #{done["tag"]} from #{plural(done["changed"], "book", "books")}. Undo with shelf undo."

        open = MapSet.reject(socket.assigns.open_tags, &Query.below?(&1, path))

        {:noreply,
         socket
         |> assign(notice: notice, open_tags: open, tag_action: nil, tag_error: nil)
         |> store_open_tags()
         |> patch(q: Query.move_tags(socket.assigns.q, path, nil), offset: nil)}

      {:error, {kind, message}} ->
        {:noreply, assign(socket, tag_error: error_text(kind, message))}
    end
  end

  def handle_event(event, _params, socket) when event in ~w(tag_rename tag_merge tag_delete),
    do: {:noreply, socket}

  # -- selection and bulk edit

  def handle_event("select_mode", _params, socket) do
    selecting = not socket.assigns.select_mode

    {:noreply,
     assign(socket,
       select_mode: selecting,
       topic_lists: if(selecting, do: topic_lists(), else: []),
       topic_error: nil,
       selected: MapSet.new(),
       bulk: nil,
       bulk_error: nil
     )}
  end

  def handle_event("add_to_list", %{"list" => list}, socket) do
    ids = Enum.sort(socket.assigns.selected)

    case ids != [] && Rpc.call("lists.add", %{"list" => list, "ids" => ids}) do
      false ->
        {:noreply, socket}

      {:ok, done} ->
        {:noreply,
         assign(socket,
           notice: "Added #{plural(done["changed"], "book", "books")} to #{done["name"]}.",
           select_mode: false,
           selected: MapSet.new(),
           bulk: nil,
           topic_error: nil
         )}

      {:error, {kind, message}} ->
        {:noreply, assign(socket, topic_error: error_text(kind, message))}
    end
  end

  def handle_event("pick", %{"id" => id}, socket) do
    set = socket.assigns.selected
    set = if id in set, do: MapSet.delete(set, id), else: MapSet.put(set, id)
    {:noreply, assign(socket, selected: set, bulk: nil)}
  end

  def handle_event("pick_page", _params, socket) do
    ids = for book <- socket.assigns.list["items"], do: book["id"]

    {:noreply,
     assign(socket, selected: MapSet.union(socket.assigns.selected, MapSet.new(ids)), bulk: nil)}
  end

  def handle_event("clear_selection", _params, socket),
    do: {:noreply, assign(socket, selected: MapSet.new(), bulk: nil)}

  def handle_event("bulk_open", _params, socket) do
    if MapSet.size(socket.assigns.selected) == 0,
      do: {:noreply, socket},
      else:
        {:noreply,
         assign(socket, bulk: %{draft: %{}, preview: nil, params: nil}, bulk_error: nil)}
  end

  def handle_event("bulk_close", _params, socket),
    do: {:noreply, assign(socket, bulk: nil, bulk_error: nil)}

  def handle_event("bulk_change", params, %{assigns: %{bulk: bulk}} = socket) when bulk != nil,
    do:
      {:noreply,
       assign(socket, bulk: %{bulk | draft: Map.drop(params, ["_target"]), preview: nil})}

  def handle_event("bulk_preview", params, %{assigns: %{bulk: bulk}} = socket) when bulk != nil do
    rpc_params = bulk_params(socket.assigns.selected, params, false)

    case Rpc.call("works.bulkEdit", rpc_params) do
      {:ok, result} ->
        {:noreply,
         assign(socket,
           bulk: %{bulk | draft: params, preview: result, params: rpc_params},
           bulk_error: nil
         )}

      {:error, {kind, message}} ->
        {:noreply,
         assign(socket, bulk: %{bulk | draft: params}, bulk_error: error_text(kind, message))}
    end
  end

  def handle_event("bulk_apply", _params, %{assigns: %{bulk: %{params: params}}} = socket)
      when params != nil do
    case Rpc.call("works.bulkEdit", Map.put(params, "apply", true), timeout: 120_000) do
      {:ok, result} ->
        {:noreply,
         socket
         |> assign(
           notice: "Changed #{plural(result["changed"], "book", "books")}. Undo with shelf undo.",
           select_mode: false,
           selected: MapSet.new(),
           bulk: nil,
           bulk_error: nil
         )
         |> load()
         |> load_tags()}

      {:error, {kind, message}} ->
        {:noreply, assign(socket, bulk_error: error_text(kind, message))}
    end
  end

  def handle_event("bulk_apply", _params, socket), do: {:noreply, socket}

  # -- new works: a file from the person's computer, or a paper from the internet

  def handle_event("dialog", %{"name" => name}, socket) when name in ["new", "paper"],
    do: {:noreply, assign(socket, dialog: name, dialog_error: nil, new_work: %{})}

  def handle_event("dialog_close", _params, socket) do
    for entry <- socket.assigns.uploads.file.entries,
        do: cancel_upload(socket, :file, entry.ref)

    {:noreply, assign(socket, dialog: nil, dialog_error: nil, new_work: %{})}
  end

  def handle_event("cancel_upload", %{"ref" => ref}, socket),
    do: {:noreply, cancel_upload(socket, :file, ref)}

  def handle_event("new_change", params, socket),
    do: {:noreply, assign(socket, new_work: Map.take(params, ~w(title author year kind url)))}

  def handle_event("new_create", params, socket) do
    values = Map.take(params, ~w(title author year kind url))
    socket = assign(socket, new_work: values)

    results =
      consume_uploaded_entries(socket, :file, fn %{path: path}, entry ->
        {:ok, create_work(path, entry.client_name, values)}
      end)

    case results do
      [] ->
        create_without_file(socket, values)

      [{:ok, %{"work" => id}}] ->
        {:noreply, push_navigate(socket, to: "/works/" <> id)}

      [{:error, message}] ->
        {:noreply, assign(socket, dialog_error: message)}
    end
  end

  def handle_event("paper_fetch", %{"paper" => paper}, socket) do
    paper = String.trim(paper)

    if paper == "" do
      {:noreply, assign(socket, dialog_error: "Enter a DOI or an arXiv ID first.")}
    else
      case Rpc.call("works.fetch", %{"paper" => paper}, timeout: 120_000) do
        {:ok, %{"work" => id}} ->
          {:noreply, push_navigate(socket, to: "/works/" <> id)}

        {:error, {kind, message}} ->
          {:noreply, assign(socket, dialog_error: error_text(kind, message))}
      end
    end
  end

  # -- saved searches

  def handle_event("save_search", %{"name" => name}, socket) do
    name = String.trim(name)

    case Rpc.call("savedSearches.save", %{"name" => name, "query" => socket.assigns.q}) do
      {:ok, saved} ->
        {:noreply,
         socket
         |> assign(notice: "Saved the search #{saved["name"]}.", saved_error: nil)
         |> load_saved()}

      {:error, {kind, message}} ->
        {:noreply, assign(socket, saved_error: error_text(kind, message))}
    end
  end

  def handle_event("remove_saved", %{"name" => name}, socket) do
    case Rpc.call("savedSearches.remove", %{"name" => name}) do
      {:ok, _} ->
        {:noreply,
         socket
         |> assign(notice: "Removed the saved search #{name}.", saved_error: nil)
         |> load_saved()}

      {:error, {kind, message}} ->
        {:noreply, assign(socket, saved_error: error_text(kind, message))}
    end
  end

  def handle_event("clear", _params, socket), do: {:noreply, patch(socket, q: nil, offset: nil)}

  def handle_event("sort", %{"sort" => sort}, socket),
    do: {:noreply, patch(socket, sort: if(sort == "title", do: nil, else: sort), offset: nil)}

  def handle_event("order", _params, socket),
    do:
      {:noreply,
       patch(socket,
         order: if(socket.assigns.order == "desc", do: nil, else: "desc"),
         offset: nil
       )}

  def handle_event("view", %{"view" => view}, socket) when view in ["grid", "list"] do
    {:noreply,
     socket |> push_event("store", %{key: "shelf.view", value: view}) |> patch(view: view)}
  end

  def handle_event("size", %{"limit" => limit}, socket) do
    {:noreply,
     socket
     |> push_event("store", %{key: "shelf.pageSize", value: limit})
     |> patch(limit: limit, offset: nil)}
  end

  def handle_event("page", %{"n" => n}, socket) do
    limit = limit(socket)
    {:noreply, patch(socket, offset: (int(n, 1) - 1) * limit)}
  end

  def handle_event("facet_sort", %{"group" => group, "order" => order}, socket) do
    next = Query.with_facet_order(socket.assigns.facet_sort, group, order)
    {:noreply, patch(socket, facetSort: if(next == "", do: nil, else: next))}
  end

  def handle_event("more", %{"group" => group}, socket) do
    set = socket.assigns.expanded

    {:noreply,
     assign(socket,
       expanded: if(group in set, do: MapSet.delete(set, group), else: MapSet.put(set, group))
     )}
  end

  # What the browser kept; used where the address names nothing.
  def handle_event("prefs", params, socket) do
    stored = %{
      view: if(params["view"] in ["grid", "list"], do: params["view"]),
      limit: int(params["limit"], nil)
    }

    open = String.split(params["openTags"] || "", "\n", trim: true)

    {:noreply,
     socket
     |> assign(stored: stored, open_tags: Enum.into(open, socket.assigns.open_tags))
     |> load()}
  end

  defp opened?(open, path) do
    lower = String.downcase(path)
    Enum.any?(open, &(String.downcase(&1) == lower))
  end

  defp store_open_tags(socket) do
    value = socket.assigns.open_tags |> Enum.sort() |> Enum.join("\n")
    push_event(socket, "store", %{key: "shelf.openTags", value: value})
  end

  # After a rename or a merge the chosen and the open folders follow the tag to its new place.
  defp tag_moved(socket, verb, joiner, %{"from" => from, "to" => to} = done) do
    notice =
      "#{verb} #{from} #{joiner} #{to} on #{plural(done["changed"], "book", "books")}. Undo with shelf undo."

    open =
      MapSet.new(socket.assigns.open_tags, fn path ->
        if Query.below?(path, from), do: Query.move_path(path, from, to), else: path
      end)

    socket
    |> assign(
      notice: notice,
      open_tags: open,
      tag_action: nil,
      tag_error: nil,
      tag_merge: nil
    )
    |> store_open_tags()
    |> patch(q: Query.move_tags(socket.assigns.q, from, to), offset: nil)
  end

  defp create_work(path, client_name, values) do
    ShelfWeb.Upload.with_copy(path, client_name, fn copy ->
      call_create(%{"path" => copy}, values)
    end)
  end

  # A book that is only online has a web address and no file (F-GRP-11).
  defp create_without_file(socket, values) do
    case String.trim(values["url"] || "") do
      "" ->
        {:noreply, assign(socket, dialog_error: "Choose a file or give a web address.")}

      _ ->
        case call_create(%{}, values) do
          {:ok, %{"work" => id}} -> {:noreply, push_navigate(socket, to: "/works/" <> id)}
          {:error, message} -> {:noreply, assign(socket, dialog_error: message)}
        end
    end
  end

  defp call_create(args, values) do
    args =
      args
      |> put_text("url", values["url"])
      |> put_text("title", values["title"])
      |> put_text("kind", values["kind"])
      |> put_text("year", values["year"])
      |> put_unless_empty("authors", tag_list(values["author"]) |> Enum.take(1))

    case Rpc.call("works.create", args, timeout: 300_000) do
      {:ok, out} -> {:ok, out}
      {:error, {kind, message}} -> {:error, error_text(kind, message)}
    end
  end

  defp put_text(map, key, value) do
    case String.trim(value || "") do
      "" -> map
      text -> Map.put(map, key, if(key == "year", do: int(text, text), else: text))
    end
  end

  # The change that the form describes, for the ticked works; the empty fields change nothing.
  defp topic_lists do
    case Rpc.call("lists.list", %{}) do
      {:ok, %{"lists" => lists}} -> lists
      _ -> []
    end
  end

  defp bulk_params(selected, form, apply) do
    set =
      for field <- ~w(readStatus language publisher year),
          value = String.trim(form[field] || ""),
          value != "",
          into: %{},
          do: {field, if(field == "year", do: int(value, value), else: value)}

    %{"ids" => Enum.sort(selected), "apply" => apply}
    |> put_unless_empty("set", set)
    |> put_unless_empty("addTags", tag_list(form["addTags"]))
    |> put_unless_empty("removeTags", tag_list(form["removeTags"]))
  end

  defp tag_list(nil), do: []

  defp tag_list(text),
    do: text |> String.split(",") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))

  defp put_unless_empty(map, _key, value) when value in [%{}, []], do: map
  defp put_unless_empty(map, key, value), do: Map.put(map, key, value)

  # -- the address

  defp patch(socket, changes) do
    a = socket.assigns

    current = %{
      q: a.q,
      sort: a.sort,
      order: if(a.order == "desc", do: "desc"),
      offset: a.offset,
      limit: a.limit_param,
      view: a.view_param,
      facetSort: a.facet_sort
    }

    query =
      current
      |> Map.merge(Map.new(changes))
      |> Enum.reject(fn {k, v} -> v in [nil, "", 0] or (k == :sort and v == "title") end)
      |> Enum.sort()
      |> Map.new(fn {k, v} -> {Atom.to_string(k), to_string(v)} end)

    push_patch(socket,
      to: if(query == %{}, do: "/library", else: "/library?" <> URI.encode_query(query))
    )
  end

  defp int(nil, default), do: default

  defp int(text, default) when is_binary(text) do
    case Integer.parse(text) do
      {n, ""} -> n
      _ -> default
    end
  end

  defp int(n, _) when is_integer(n), do: n

  # -- the page

  defp page_info(list, limit, offset) do
    page = div(offset, limit) + 1
    count = max(1, ceil(list["total"] / limit))
    last = min(offset + limit, list["total"])
    first = if list["total"] == 0, do: 0, else: offset + 1

    shown =
      Enum.uniq([1, page - 1, page, page + 1, count])
      |> Enum.filter(&(&1 >= 1 and &1 <= count))
      |> Enum.sort()

    numbers =
      Enum.flat_map(Enum.with_index(shown), fn
        {n, 0} -> [n]
        {n, i} -> if n - Enum.at(shown, i - 1) > 1, do: [:gap, n], else: [n]
      end)

    %{page: page, count: count, first: first, last: last, numbers: numbers}
  end

  defp size_choices(limit) do
    sizes = Settings.page_sizes()
    if limit in sizes, do: sizes, else: Enum.sort([limit | sizes])
  end

  defp visible(values, group, expanded),
    do: if(group in expanded, do: values, else: Enum.take(values, 10))

  defp plural(1, one, _many), do: "1 #{one}"
  defp plural(n, _one, many), do: "#{n} #{many}"

  defp authors(book), do: Enum.join(book["authors"] || [], ", ")

  @impl true
  def render(assigns) do
    assigns =
      assign(assigns,
        sort_fields: @sort_fields,
        # The tags are folders of their own (F-APP-23), not a flat group of filters.
        groups: Enum.reject(Query.groups(), &(elem(&1, 0) == "tags")),
        view: view(%{assigns: assigns}),
        limit: limit(%{assigns: assigns}),
        tokens: Query.tokens(assigns.q)
      )

    ~H"""
    <Layouts.app flash={@flash}>
      <div id="library" phx-hook="Prefs" class="space-y-4">
        <header class="flex flex-wrap items-baseline gap-x-4">
          <h1 class="text-2xl font-semibold">Library</h1>
          <p :if={@list} class="opacity-70">{plural(@list["total"], "book", "books")}</p>
        </header>

        <div class="flex flex-wrap items-center gap-3">
          <form id="sort-form" phx-change="sort" class="flex items-center gap-2">
            <span id="sort-label" class="whitespace-nowrap text-sm opacity-70">Sort by</span>
            <select name="sort" aria-label="Sort by" class="select select-bordered select-sm">
              <option :for={{value, label} <- @sort_fields} value={value} selected={value == @sort}>
                {label}
              </option>
            </select>
          </form>
          <button
            type="button"
            class="btn btn-sm"
            phx-click="order"
            aria-label={"Sort order: #{if @order == "desc", do: "descending", else: "ascending"}"}
          >
            {if @order == "desc", do: "↓", else: "↑"}
          </button>
          <div class="join" role="group" aria-label="View">
            <button
              :for={{v, label} <- [{"grid", "Grid"}, {"list", "List"}]}
              type="button"
              phx-click="view"
              phx-value-view={v}
              aria-label={label}
              aria-pressed={to_string(@view == v)}
              class={["btn btn-sm join-item", @view == v && "btn-active"]}
            >{label}</button>
          </div>
          <button
            type="button"
            class={["btn btn-sm", @select_mode && "btn-active"]}
            phx-click="select_mode"
            aria-label="Select books"
            aria-pressed={to_string(@select_mode)}
          >
            Select
          </button>
          <div class="flex gap-2 sm:ml-auto">
            <button
              type="button"
              class="btn btn-sm btn-primary"
              phx-click="dialog"
              phx-value-name="new"
              aria-label="New work"
            >
              <.icon name="hero-plus-micro" class="size-4" /> New work
            </button>
            <button
              type="button"
              class="btn btn-sm"
              phx-click="dialog"
              phx-value-name="paper"
              aria-label="Add paper"
            >
              <.icon name="hero-document-arrow-down-micro" class="size-4" /> Add paper
            </button>
          </div>
        </div>

        <p :if={@notice} role="status" class="border-l-4 border-primary bg-base-200 p-2">{@notice}</p>

        <div :if={@select_mode} class="flex flex-wrap items-center gap-3">
          <span>{MapSet.size(@selected)} selected</span>
          <button type="button" class="btn btn-sm" phx-click="pick_page" aria-label="Select this page">
            Select this page
          </button>
          <button
            type="button"
            class="btn btn-sm"
            phx-click="clear_selection"
            aria-label="Clear selection"
          >
            Clear selection
          </button>
          <button
            type="button"
            class="btn btn-sm btn-primary"
            phx-click="bulk_open"
            disabled={MapSet.size(@selected) == 0}
            aria-label="Edit selection"
          >
            Edit selection
          </button>
          <form
            :if={@topic_lists != []}
            id="add-to-list"
            phx-submit="add_to_list"
            class="flex items-center gap-2"
          >
            <select name="list" aria-label="Topic list" class="select select-bordered select-sm">
              <option :for={list <- @topic_lists} value={list["id"]}>{list["name"]}</option>
            </select>
            <button
              type="submit"
              class="btn btn-sm"
              disabled={MapSet.size(@selected) == 0}
              aria-label="Add to list"
            >
              Add to list
            </button>
          </form>
          <a :if={@topic_lists == []} href="/reading-list" class="link text-sm">Make a topic list</a>
        </div>
        <p :if={@topic_error} role="alert" class="alert alert-error">{@topic_error}</p>

        <section :if={@dialog == "new"} aria-label="New work" class="panel space-y-5 p-5 sm:p-6">
          <header class="space-y-1">
            <h2 class="text-2xl font-semibold">New work</h2>
            <p class="max-w-prose text-sm opacity-70">
              One file becomes a work of its own, even if it matches a work in the library.
            </p>
          </header>
          <form id="new-work" phx-change="new_change" phx-submit="new_create" class="space-y-5">
            <.upload_zone
              upload={@uploads.file}
              label="File of the new work"
              hint="EPUB or PDF; MOBI, AZW3, CBZ, TXT and Markdown work too."
            />
            <label class="grid gap-1 text-sm">
              <span class="font-semibold">Web address</span>
              <span class="opacity-70">
                For a book that is only online and has no file. Then the title is needed.
              </span>
              <input
                type="url"
                name="url"
                value={@new_work["url"]}
                placeholder="https://"
                class="input input-bordered w-full"
              />
            </label>
            <fieldset class="grid gap-3 sm:grid-cols-[1fr_1fr_8rem]">
              <legend class="mb-2 text-sm">
                <span class="block font-semibold">Details</span>
                <span class="opacity-70">What you leave empty is read from the file.</span>
              </legend>
              <label class="grid gap-1 text-sm sm:col-span-3">
                Title
                <input
                  type="text"
                  name="title"
                  value={@new_work["title"]}
                  placeholder="From the file"
                  class="input input-bordered w-full"
                />
              </label>
              <label class="grid gap-1 text-sm sm:col-span-2">
                Author
                <input
                  type="text"
                  name="author"
                  value={@new_work["author"]}
                  placeholder="From the file"
                  class="input input-bordered w-full"
                />
              </label>
              <label class="grid gap-1 text-sm">
                Year
                <input
                  type="text"
                  inputmode="numeric"
                  name="year"
                  value={@new_work["year"]}
                  placeholder="From the file"
                  class="input input-bordered w-full"
                />
              </label>
              <label class="grid gap-1 text-sm sm:col-span-3">
                Type
                <select name="kind" aria-label="Type" class="select select-bordered w-full sm:w-72">
                  <option
                    :for={
                      {v, l} <- [
                        {"", "Let the file decide"},
                        {"book", "Book"},
                        {"paper", "Paper"},
                        {"article", "Article (Markdown file)"}
                      ]
                    }
                    value={v}
                    selected={@new_work["kind"] == v}
                  >
                    {l}
                  </option>
                </select>
              </label>
            </fieldset>
            <p :if={@dialog_error} role="alert" class="alert alert-error">
              {@dialog_error}
            </p>
            <div class="flex flex-wrap gap-2 border-t border-base-300 pt-4">
              <button
                type="submit"
                class="btn btn-primary"
                disabled={Enum.any?(@uploads.file.entries, &(!&1.valid?))}
              >
                Create work
              </button>
              <button
                type="button"
                class="btn btn-ghost"
                phx-click="dialog_close"
                aria-label="Cancel new work"
              >
                Cancel
              </button>
            </div>
          </form>
        </section>

        <section :if={@dialog == "paper"} aria-label="Add paper" class="panel space-y-5 p-5 sm:p-6">
          <header class="space-y-1">
            <h2 class="text-2xl font-semibold">Add paper</h2>
            <p class="max-w-prose text-sm opacity-70">
              Loads the details and the open-access PDF of a paper from the internet, now and only now.
            </p>
          </header>
          <form id="add-paper" phx-submit="paper_fetch" class="grid max-w-xl gap-4">
            <label class="grid gap-1">
              DOI or arXiv ID
              <input
                type="text"
                name="paper"
                placeholder="e.g. 1706.03762"
                aria-label="DOI or arXiv ID"
                class="input input-bordered w-full"
              />
            </label>
            <p :if={@dialog_error} role="alert" class="alert alert-error">{@dialog_error}</p>
            <div class="flex flex-wrap gap-2 border-t border-base-300 pt-4">
              <button type="submit" class="btn btn-primary">Fetch paper</button>
              <button
                type="button"
                class="btn btn-ghost"
                phx-click="dialog_close"
                aria-label="Cancel adding a paper"
              >
                Cancel
              </button>
            </div>
          </form>
        </section>

        <.bulk_panel :if={@bulk} bulk={@bulk} count={MapSet.size(@selected)} error={@bulk_error} />

        <div class="grid gap-8 md:grid-cols-[15rem_minmax(0,1fr)]">
          <aside aria-label="Filters" class="space-y-5">
            <section :if={@saved != [] || @q != ""} aria-label="Saved searches">
              <h3 class="font-semibold">Saved searches</h3>
              <p :if={@saved_error} role="alert" class="alert alert-error">{@saved_error}</p>
              <ul :if={@saved != []} class="mt-1">
                <li :for={item <- @saved} class="flex items-center justify-between gap-2">
                  <a
                    href={saved_link(item["query"])}
                    title={item["query"]}
                    aria-label={item["name"]}
                    class="link"
                  >
                    {item["name"]}
                  </a>
                  <button
                    type="button"
                    class="btn btn-ghost btn-xs"
                    phx-click="remove_saved"
                    phx-value-name={item["name"]}
                    aria-label={"Remove saved search #{item["name"]}"}
                  >
                    ×
                  </button>
                </li>
              </ul>
              <form
                :if={@q != ""}
                id="save-search-form"
                phx-submit="save_search"
                class="mt-2 flex gap-2"
              >
                <input
                  type="text"
                  name="name"
                  aria-label="Name of the search"
                  placeholder="Name of the search"
                  required
                  class="input input-bordered input-sm w-full"
                />
                <button type="submit" class="btn btn-sm">Save search</button>
              </form>
            </section>
            <.tag_tree
              :if={@tag_tree}
              tree={@tag_tree}
              open={@open_tags}
              selected={Query.tag_values(@q)}
              untagged={Query.untagged?(@q)}
              action={@tag_action}
              error={@tag_error}
              merge={@tag_merge}
            />
            <section :for={{key, label, field} <- @groups} :if={@list && @list["facets"][key] != []}>
              <div class="flex items-baseline justify-between gap-2">
                <h3 class="font-semibold">{label}</h3>
                <form :if={Query.sortable?(key)} id={"facet-sort-#{key}"} phx-change="facet_sort">
                  <input type="hidden" name="group" value={key} />
                  <select name="order" aria-label={"Sort #{label}"} class="select select-xs">
                    <option
                      :for={{value, name} <- Query.facet_orders()}
                      value={value}
                      selected={value == Query.facet_order(@facet_sort, key)}
                    >
                      {name}
                    </option>
                  </select>
                </form>
              </div>
              <ul class="mt-1">
                <li :for={item <- visible(@list["facets"][key], key, @expanded)}>
                  <button
                    type="button"
                    phx-click="toggle"
                    phx-value-field={field}
                    phx-value-choice={item["value"]}
                    aria-pressed={to_string(Query.has?(@q, Query.filter_token(field, item["value"])))}
                    aria-label={"#{label}: #{item["value"]}"}
                    class={[
                      "flex w-full justify-between gap-3 rounded px-2 py-0.5 text-left hover:bg-base-200",
                      Query.has?(@q, Query.filter_token(field, item["value"])) &&
                        "bg-primary text-primary-content"
                    ]}
                  >
                    <span class="truncate">{item["value"]}</span><span class="opacity-70">{item[
                      "count"
                    ]}</span>
                  </button>
                </li>
              </ul>
              <button
                :if={length(@list["facets"][key]) > 10}
                type="button"
                class="link text-sm"
                phx-click="more"
                phx-value-group={key}
              >
                {if key in @expanded,
                  do: "Show fewer",
                  else: "Show all #{length(@list["facets"][key])}"}
              </button>
            </section>
          </aside>

          <div class="min-w-0 space-y-4">
            <ul :if={@tokens != []} class="flex flex-wrap gap-2" aria-label="Active filters">
              <li :for={token <- @tokens}>
                <button
                  type="button"
                  phx-click="remove"
                  phx-value-token={token}
                  aria-label={"Remove filter #{Query.describe(token)}"}
                  class="badge badge-lg gap-1"
                >
                  {Query.describe(token)} <span aria-hidden="true">×</span>
                </button>
              </li>
            </ul>

            <p :if={@error} role="alert" class="alert alert-error">{@error}</p>

            <section :if={@list && @list["total"] == 0 && @q == ""} class="py-8">
              <h2 class="text-xl font-semibold">Your library is empty</h2>
              <p>
                Add books with <code>shelf import &lt;folder&gt;</code>
                or the Tools page, then reload this page.
              </p>
            </section>

            <section :if={@list && @list["total"] == 0 && @q != ""} class="py-8">
              <h2 class="text-xl font-semibold">No books match these filters</h2>
              <button
                type="button"
                class="btn btn-sm mt-2"
                phx-click="clear"
                aria-label="Clear filters"
              >Clear filters</button>
            </section>

            <ul
              :if={@list && @list["total"] > 0 && @view == "grid"}
              aria-label="Books"
              class="grid grid-cols-[repeat(auto-fill,minmax(9.5rem,1fr))] gap-6"
            >
              <li :for={book <- @list["items"]} class="relative">
                <.tick :if={@select_mode} book={book} selected={@selected} />
                <a
                  href={"/works/#{book["id"]}"}
                  data-nav
                  class="block space-y-1"
                  aria-label={book["title"]}
                >
                  <.cover book={book} />
                  <span class="block font-semibold leading-tight">{book["title"]}</span>
                  <span :if={book["authors"] != []} class="block text-sm opacity-80">{authors(book)}</span>
                  <span :if={book["year"]} class="block text-sm opacity-60">{book["year"]}</span>
                </a>
              </li>
            </ul>

            <ul
              :if={@list && @list["total"] > 0 && @view == "list"}
              aria-label="Books"
              class="divide-y divide-base-300"
            >
              <li :for={book <- @list["items"]} class="relative">
                <.tick :if={@select_mode} book={book} selected={@selected} />
                <a
                  href={"/works/#{book["id"]}"}
                  data-nav
                  aria-label={book["title"]}
                  class="grid grid-cols-[3rem_minmax(0,1fr)_4rem_8rem_6rem] items-center gap-4 py-2"
                >
                  <.cover book={book} />
                  <span class="min-w-0">
                    <span class="block font-semibold">{book["title"]}</span>
                    <span :if={book["subtitle"]} class="block text-sm opacity-70">{book["subtitle"]}</span>
                    <span class="block text-sm">{authors(book)}</span>
                  </span>
                  <span class="opacity-70">{book["year"]}</span>
                  <span class="opacity-70">{Enum.join(book["formats"] || [], ", ")}</span>
                  <span class="opacity-70">{book["readStatus"]}</span>
                </a>
              </li>
            </ul>

            <.pager
              :if={@list && @list["total"] > 0}
              info={page_info(@list, @limit, @offset)}
              total={@list["total"]}
              limit={@limit}
              sizes={size_choices(@limit)}
            />
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end

  attr :book, :map, required: true
  attr :selected, :any, required: true

  defp tick(assigns) do
    ~H"""
    <input
      type="checkbox"
      class="checkbox checkbox-primary absolute left-1 top-1 z-10 bg-base-100"
      aria-label={"Select #{@book["title"]}"}
      checked={@book["id"] in @selected}
      phx-click="pick"
      phx-value-id={@book["id"]}
    />
    """
  end

  attr :bulk, :map, required: true
  attr :count, :integer, required: true
  attr :error, :string, default: nil

  defp bulk_panel(assigns) do
    ~H"""
    <section
      id="bulk"
      aria-label="Edit selection"
      class="space-y-3 rounded border border-base-300 p-4"
    >
      <h2 class="text-lg font-semibold">Edit {plural(@count, "book", "books")}</h2>
      <p class="text-sm opacity-70">
        Empty fields change nothing. Tags are separated by commas. Changes are shown before they are made.
      </p>
      <form
        id="bulk-form"
        phx-change="bulk_change"
        phx-submit="bulk_preview"
        class="grid gap-3 sm:grid-cols-2"
      >
        <label class="grid gap-1">
          Reading status
          <select name="readStatus" class="select select-bordered select-sm">
            <option value="">(keep)</option>
            <option
              :for={v <- ~w(unread reading read)}
              value={v}
              selected={@bulk.draft["readStatus"] == v}
            >
              {v}
            </option>
          </select>
        </label>
        <label class="grid gap-1">
          Language
          <input
            type="text"
            name="language"
            value={@bulk.draft["language"]}
            class="input input-bordered input-sm"
          />
        </label>
        <label class="grid gap-1">
          Publisher
          <input
            type="text"
            name="publisher"
            value={@bulk.draft["publisher"]}
            class="input input-bordered input-sm"
          />
        </label>
        <label class="grid gap-1">
          Year
          <input
            type="text"
            name="year"
            value={@bulk.draft["year"]}
            class="input input-bordered input-sm"
          />
        </label>
        <label class="grid gap-1">
          Add tags
          <input
            type="text"
            name="addTags"
            value={@bulk.draft["addTags"]}
            class="input input-bordered input-sm"
          />
        </label>
        <label class="grid gap-1">
          Remove tags
          <input
            type="text"
            name="removeTags"
            value={@bulk.draft["removeTags"]}
            class="input input-bordered input-sm"
          />
        </label>
        <div class="flex gap-2 sm:col-span-2">
          <button type="submit" class="btn btn-sm btn-primary">Preview changes</button>
          <button
            type="button"
            class="btn btn-sm"
            phx-click="bulk_close"
            aria-label="Cancel editing the selection"
          >
            Cancel
          </button>
        </div>
      </form>
      <p :if={@error} role="alert" class="alert alert-error">{@error}</p>
      <div :if={@bulk.preview} class="space-y-2">
        <p>
          {@bulk.preview["changed"]} of {plural(@bulk.preview["matched"], "book", "books")} change
        </p>
        <ul class="text-sm">
          <li :for={work <- @bulk.preview["works"]}>
            <strong>{work["title"]}</strong>
            <span :for={c <- work["changes"]} class="ml-2 opacity-80">
              {c["field"]}: {c["from"] || "(none)"} → {c["to"] || "(none)"}
            </span>
          </li>
        </ul>
        <button
          type="button"
          class="btn btn-sm btn-primary"
          phx-click="bulk_apply"
          disabled={@bulk.preview["changed"] == 0}
          aria-label={"Apply to #{plural(@bulk.preview["changed"], "book", "books")}"}
        >
          Apply to {plural(@bulk.preview["changed"], "book", "books")}
        </button>
      </div>
    </section>
    """
  end

  attr :info, :map, required: true
  attr :total, :integer, required: true
  attr :limit, :integer, required: true
  attr :sizes, :list, required: true

  defp pager(assigns) do
    ~H"""
    <nav aria-label="Pages" class="flex flex-wrap items-center gap-3">
      <button
        type="button"
        class="btn btn-sm"
        phx-click="page"
        phx-value-n={@info.page - 1}
        disabled={@info.page <= 1}
        aria-label="Previous page"
      >Previous page</button>
      <ol class="flex gap-1">
        <li :for={n <- @info.numbers}>
          <span :if={n == :gap} aria-hidden="true" class="opacity-60">…</span>
          <button
            :if={n != :gap}
            type="button"
            phx-click="page"
            phx-value-n={n}
            aria-label={"Page #{n}"}
            aria-current={if n == @info.page, do: "page"}
            class={["btn btn-sm", n == @info.page && "btn-active"]}
          >{n}</button>
        </li>
      </ol>
      <button
        type="button"
        class="btn btn-sm"
        phx-click="page"
        phx-value-n={@info.page + 1}
        disabled={@info.page >= @info.count}
        aria-label="Next page"
      >Next page</button>
      <span class="opacity-70">{@info.first}–{@info.last} of {@total}</span>
      <span class="opacity-70">Page {@info.page} of {@info.count}</span>
      <form id="size-form" phx-change="size" class="flex items-center gap-2">
        <label for="page-size" class="whitespace-nowrap opacity-70">Works per page</label>
        <select id="page-size" name="limit" class="select select-bordered select-sm">
          <option :for={size <- @sizes} value={size} selected={size == @limit}>{size}</option>
        </select>
      </form>
    </nav>
    """
  end
end
