defmodule ShelfWebWeb.LibraryLive do
  @moduledoc """
  The library as a shelf: covers or rows, filters (facets and chips), sort, paging and the page size.

  Everything that shapes the list is in the address (`q`, `sort`, `order`, `offset`, `limit`, `view`, `facetSort`),
  so a reload or a link keeps it. The view and the page size that a person chose are also handed to the browser to
  keep (the `Prefs` hook); they are used when the address names none. Order of precedence for the page size:
  address, browser, `[ui] page_size` of the config.
  """
  use ShelfWebWeb, :live_view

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
       list: nil,
       error: nil
     )}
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

    {:noreply, load(socket)}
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

  defp error_text(kind, message) when kind in [:unavailable, :timeout],
    do: "shelf is not reachable: #{message}"

  defp error_text(_kind, message), do: message

  # -- events

  @impl true
  def handle_event("toggle", %{"field" => field, "value" => value}, socket) do
    token = Query.filter_token(field, value)
    q = socket.assigns.q
    next = if Query.has?(q, token), do: Query.remove(q, token), else: Query.add(q, token)
    {:noreply, patch(socket, q: next, offset: nil)}
  end

  def handle_event("remove", %{"token" => token}, socket),
    do: {:noreply, patch(socket, q: Query.remove(socket.assigns.q, token), offset: nil)}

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

    {:noreply, socket |> assign(stored: stored) |> load()}
  end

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

  defp cloth(id), do: rem(:erlang.phash2(id), 6)
  defp authors(book), do: Enum.join(book["authors"] || [], ", ")

  @impl true
  def render(assigns) do
    assigns =
      assign(assigns,
        sort_fields: @sort_fields,
        groups: Query.groups(),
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
            <span id="sort-label">Sort by</span>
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
        </div>

        <div class="grid gap-8 md:grid-cols-[15rem_minmax(0,1fr)]">
          <aside aria-label="Filters" class="space-y-5">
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
                    phx-value-value={item["value"]}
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
              <li :for={book <- @list["items"]}>
                <a href={"/works/#{book["id"]}"} class="block space-y-1" aria-label={book["title"]}>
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
              <li :for={book <- @list["items"]}>
                <a
                  href={"/works/#{book["id"]}"}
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

  defp cover(%{book: %{"hasCover" => true}} = assigns) do
    ~H"""
    <img
      src={"/works/#{@book["id"]}/cover"}
      alt=""
      loading="lazy"
      class="aspect-[2/3] w-full rounded object-contain object-bottom shadow"
    />
    """
  end

  defp cover(assigns) do
    ~H"""
    <div
      data-spine
      aria-hidden="true"
      class={[
        "flex aspect-[2/3] w-full flex-col justify-between gap-2 overflow-hidden rounded p-3 text-white shadow",
        cloth_class(@book["id"])
      ]}
    >
      <span class="font-serif font-semibold leading-tight line-clamp-5">{@book["title"]}</span>
      <span :if={@book["authors"] != []} class="text-xs opacity-85">{authors(@book)}</span>
    </div>
    """
  end

  defp cloth_class(id) do
    Enum.at(
      ~w(bg-red-800 bg-emerald-800 bg-sky-800 bg-amber-700 bg-violet-800 bg-stone-700),
      cloth(id)
    )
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
        <label for="page-size" class="opacity-70">Works per page</label>
        <select id="page-size" name="limit" class="select select-bordered select-sm">
          <option :for={size <- @sizes} value={size} selected={size == @limit}>{size}</option>
        </select>
      </form>
    </nav>
    """
  end
end
