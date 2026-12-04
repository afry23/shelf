defmodule ShelfWebWeb.SearchLive do
  @moduledoc "Search by words, by meaning or by both; at the level of books or of passages. The state is in the address."
  use ShelfWebWeb, :live_view

  alias ShelfWeb.{Format, Rpc}

  @impl true
  def mount(_params, _session, socket),
    do: {:ok, assign(socket, page_title: "Search", result: nil, error: nil)}

  @impl true
  def handle_params(params, _uri, socket) do
    q = String.trim(params["q"] || "")
    mode = if params["mode"] in ["semantic", "hybrid"], do: params["mode"], else: "fulltext"
    scope = if params["scope"] == "title", do: "title", else: "all"
    level = if scope == "all" and params["level"] == "chunk", do: "chunk", else: "work"

    socket = assign(socket, q: q, mode: mode, scope: scope, level: level)
    {:noreply, run(socket)}
  end

  defp run(%{assigns: %{q: ""}} = socket), do: assign(socket, result: nil, error: nil)

  defp run(%{assigns: a} = socket) do
    params =
      %{"q" => a.q, "mode" => a.mode}
      |> put_if(a.mode != "fulltext", "level", a.level)
      |> put_if(a.scope == "title", "scope", "title")

    case Rpc.call("search", params) do
      {:ok, result} ->
        assign(socket, result: result, error: nil)

      {:error, {kind, message}} when kind in [:unavailable, :timeout] ->
        assign(socket, result: nil, error: "shelf is not reachable: #{message}")

      {:error, {_, message}} ->
        assign(socket, result: nil, error: message)
    end
  end

  defp put_if(map, true, key, value), do: Map.put(map, key, value)
  defp put_if(map, false, _key, _value), do: map

  @impl true
  def handle_event("mode", %{"choice" => mode}, socket),
    do:
      {:noreply,
       patch(socket,
         mode: if(mode == "fulltext", do: nil, else: mode),
         level: if(mode == "fulltext", do: nil, else: socket.assigns.level)
       )}

  def handle_event("scope", %{"choice" => scope}, socket),
    do: {:noreply, patch(socket, scope: if(scope == "title", do: "title"), level: nil)}

  def handle_event("level", %{"choice" => level}, socket),
    do: {:noreply, patch(socket, level: if(level == "work", do: nil, else: level))}

  defp patch(socket, changes) do
    a = socket.assigns

    current = %{
      q: a.q,
      mode: if(a.mode != "fulltext", do: a.mode),
      scope: if(a.scope == "title", do: "title"),
      level: if(a.level == "chunk", do: "chunk")
    }

    query =
      current
      |> Map.merge(Map.new(changes))
      |> Enum.reject(fn {_, v} -> v in [nil, ""] end)
      |> Map.new(fn {k, v} -> {Atom.to_string(k), v} end)

    push_patch(socket, to: "/search?" <> URI.encode_query(query))
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} q={@q}>
      <div class="mx-auto max-w-3xl space-y-4">
        <h1 class="text-2xl font-semibold">Search</h1>

        <div class="flex flex-wrap gap-3">
          <.segmented
            label="Search mode"
            event="mode"
            current={@mode}
            options={[{"fulltext", "Full text"}, {"semantic", "Meaning"}, {"hybrid", "Both"}]}
          />
          <.segmented
            label="Search scope"
            event="scope"
            current={@scope}
            options={[{"all", "Everything"}, {"title", "Titles only"}]}
          />
          <.segmented
            :if={@mode != "fulltext" and @scope == "all"}
            label="Search level"
            event="level"
            current={@level}
            options={[{"work", "Books"}, {"chunk", "Passages"}]}
          />
        </div>

        <section :if={@q == ""} class="py-6">
          <p>Type a word or a phrase in the search field.</p>
          <p class="opacity-70">
            Filters work too, for example <code>tag:cloud year:&gt;=2015</code>.
          </p>
        </section>

        <p :if={@error} role="alert" class="alert alert-error">{@error}</p>

        <div :if={@result}>
          <p :if={@result["note"]} role="status" class="alert">{@result["note"]}</p>
          <section :if={@result["total"] == 0} class="empty-state">
            <h2 class="text-xl font-semibold">Nothing found for {@q}</h2>
          </section>
          <div :if={@result["total"] > 0}>
            <p role="status" class="opacity-70">
              {Format.plural(@result["total"], "book", "books")} for “{@q}”
            </p>
            <ul aria-label="Results" class="mt-3 space-y-5">
              <li :for={item <- @result["results"]} data-nav tabindex="-1">
                <h2 class="text-lg font-semibold">
                  <a href={"/works/#{item["id"]}"} aria-label={item["title"]} class="link link-hover">{item[
                    "title"
                  ]}</a>
                </h2>
                <p class="space-x-2 text-sm">
                  <span>{Format.author_line(item["authors"])}</span>
                  <span :if={item["year"]} class="opacity-60">{item["year"]}</span>
                  <span class="opacity-60">{Enum.join(item["formats"] || [], ", ")}</span>
                </p>
                <ul :if={item["passages"] != []} class="mt-1 space-y-1">
                  <li :for={passage <- item["passages"] || []}>
                    <a
                      href={Format.read_link(passage["fileId"], passage["location"])}
                      aria-label={"Open at #{passage["where"]}"}
                      class="-mx-2 flex gap-3 rounded px-2 py-1 hover:bg-base-200"
                    >
                      <span class="w-24 shrink-0 opacity-60">{passage["where"]}</span>
                      <span data-snippet={passage["where"]}><%= for {text, hit} <- Format.snippet_parts(passage["snippet"]) do %>
                        <mark :if={hit}>{text}</mark><span :if={!hit}>{text}</span>
                      <% end %></span>
                    </a>
                  </li>
                </ul>
              </li>
            </ul>
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end

  attr :label, :string, required: true
  attr :event, :string, required: true
  attr :current, :string, required: true
  attr :options, :list, required: true

  defp segmented(assigns) do
    ~H"""
    <div class="join" role="group" aria-label={@label}>
      <button
        :for={{value, name} <- @options}
        type="button"
        phx-click={@event}
        phx-value-choice={value}
        aria-label={name}
        aria-pressed={to_string(@current == value)}
        class={["btn btn-sm join-item", @current == value && "btn-active"]}
      >{name}</button>
    </div>
    """
  end
end
