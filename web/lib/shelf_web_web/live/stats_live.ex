defmodule ShelfWebWeb.StatsLive do
  @moduledoc """
  The dashboard: the library as charts (F-APP-26) and what was read (F-STA-3). shelf counts; this page draws.

  A bar adds a filter to `q` in the address, the whole dashboard counts the works that pass it, and they are listed
  below. `bucket` (authors with so many works) only opens a part of one chart, `offset` pages the list.
  """
  use ShelfWebWeb, :live_view

  import ShelfWebWeb.Charts

  alias ShelfWeb.{Format, Query, Rpc, Settings}

  # Authors by the number of their works: {key in the address, name, from, to}.
  @buckets [
    {"1", "1 work", 1, 1},
    {"2", "2 works", 2, 2},
    {"3-5", "3–5 works", 3, 5},
    {"6-10", "6–10 works", 6, 10},
    {"11", "11 or more works", 11, nil}
  ]

  # How many authors and publishers are named; the rest is reached through the other charts.
  @top 15

  @impl true
  def mount(_params, _session, socket), do: {:ok, assign(socket, page_title: "Dashboard")}

  @impl true
  def handle_params(params, _uri, socket) do
    offset =
      case Integer.parse(params["offset"] || "") do
        {n, ""} when n > 0 -> n
        _ -> 0
      end

    socket =
      assign(socket,
        q: params["q"] || "",
        bucket: Enum.find(@buckets, &(elem(&1, 0) == params["bucket"])),
        offset: offset,
        overview: nil,
        list: nil,
        activity: nil,
        error: nil
      )

    {:noreply, load(socket)}
  end

  defp load(%{assigns: %{q: q, offset: offset}} = socket) do
    with {:ok, overview} <- Rpc.call("stats.overview", %{"q" => q}),
         {:ok, rest} <- details(q, offset) do
      assign(socket, [overview: overview] ++ rest)
    else
      {:error, {kind, message}} -> assign(socket, error: Format.error_text(kind, message))
    end
  end

  # Without a filter: what was read. With one: the works that pass it.
  defp details("", _offset) do
    with {:ok, activity} <- Rpc.call("stats", %{}), do: {:ok, [activity: activity]}
  end

  defp details(q, offset) do
    params = %{"q" => q, "sort" => "title", "offset" => offset, "limit" => Settings.page_size()}
    with {:ok, list} <- Rpc.call("works.browse", params), do: {:ok, [list: list]}
  end

  # -- addresses

  defp dash(q, more \\ []) do
    case Enum.reject([q: q] ++ more, fn {_, v} -> v in [nil, "", 0] end) do
      [] -> "/stats"
      query -> "/stats?" <> URI.encode_query(query)
    end
  end

  defp narrowed(q, field, value), do: dash(Query.add(q, Query.filter_token(field, value)))

  # -- the bars of each chart

  defp value_bars(q, values, field, label \\ &Function.identity/1) do
    for %{"value" => value, "count" => count} <- values,
        do: %{name: label.(value), count: count, to: narrowed(q, field, value)}
  end

  # A row for the works that lack the detail, if there are any.
  defp missing(q, overview, detail) do
    case overview["without"][detail] do
      0 ->
        []

      count ->
        [%{name: "Without #{detail}", count: count, to: dash(Query.add(q, "-has:#{detail}"))}]
    end
  end

  # Decades until a decade or a year is chosen, then its years.
  defp year_bars(q, years) do
    counted = for %{"value" => v, "count" => n} <- years, do: {String.to_integer(v), n}
    replaced = fn token -> dash(Query.replace(q, ["year:", "-has:year"], token)) end

    if Enum.any?(Query.tokens(q), &String.starts_with?(&1, "year:")) do
      for {year, count} <- counted,
          do: %{name: "#{year}", count: count, to: replaced.("year:#{year}")}
    else
      counted
      |> Enum.group_by(fn {year, _} -> div(year, 10) * 10 end, &elem(&1, 1))
      |> Enum.sort()
      |> Enum.map(fn {decade, counts} ->
        %{
          name: "#{decade}s",
          count: Enum.sum(counts),
          to: replaced.("year:#{decade}..#{decade + 9}")
        }
      end)
    end
  end

  # The folders below the chosen one (the top ones if none is chosen).
  defp tag_bars(q, tags) do
    chosen = List.last(Query.tag_values(q))

    for %{"value" => tag, "count" => count} <- tags, parent(tag) == chosen do
      %{
        name: tag |> String.split("/") |> List.last(),
        count: count,
        to: dash(Query.select_tag(q, tag))
      }
    end
    |> Enum.sort_by(&{-&1.count, String.downcase(&1.name)})
  end

  defp parent(tag) do
    case tag |> String.downcase() |> String.split("/") |> Enum.drop(-1) do
      [] -> nil
      parts -> Enum.join(parts, "/")
    end
  end

  defp in_bucket?(count, {_, _, from, to}), do: count >= from and (to == nil or count <= to)

  defp bucket_bars(q, authors) do
    for {key, name, _, _} = bucket <- @buckets,
        count = Enum.count(authors, &in_bucket?(&1["count"], bucket)),
        count > 0 do
      %{name: name, label: "Authors with #{name}", count: count, to: dash(q, bucket: key)}
    end
  end

  defp type_name(value), do: String.capitalize(value)

  # -- what was read

  # The months from the first to the last with a book, a month without one as 0, and at most the latest 24.
  defp months(stats) do
    counted = Map.new(stats["finishedByMonth"], &{&1["month"], &1["works"]})

    case counted |> Map.keys() |> Enum.sort() do
      [] ->
        []

      keys ->
        {first, last} = {parse(List.first(keys)), parse(List.last(keys))}

        first
        |> Stream.iterate(&next/1)
        |> Enum.take_while(&(&1 <= last))
        |> Enum.map(fn {y, m} ->
          key = "#{y}-#{String.pad_leading(Integer.to_string(m), 2, "0")}"
          {key, Map.get(counted, key, 0)}
        end)
        |> Enum.take(-24)
    end
  end

  defp parse(key) do
    [y, m] = String.split(key, "-")
    {String.to_integer(y), String.to_integer(m)}
  end

  defp next({y, 12}), do: {y + 1, 1}
  defp next({y, m}), do: {y, m + 1}

  defp empty?(s),
    do:
      s["finishedByMonth"] == [] and s["readWithoutDate"] == 0 and s["reading"] == [] and
        s["recent"] == []

  defp day(nil), do: ""
  defp day(time), do: String.slice(time, 0, 10)

  attr :items, :list, required: true
  attr :label, :string, required: true

  defp works(assigns) do
    ~H"""
    <ul aria-label={@label} class="grid gap-1">
      <li :for={item <- @items} class="flex gap-3">
        <a href={"/works/#{item["id"]}"} aria-label={item["title"]} class="link">{item["title"]}</a>
        <span class="opacity-70">{day(item["lastReadAt"])}</span>
      </li>
    </ul>
    """
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="mx-auto max-w-5xl space-y-4">
        <h1 class="text-2xl font-semibold">Dashboard</h1>
        <p :if={@error} role="alert" class="alert alert-error">{@error}</p>

        <div :if={@q != ""} class="flex flex-wrap items-center gap-2">
          <.link
            :for={token <- Query.tokens(@q)}
            patch={dash(Query.remove(@q, token))}
            aria-label={"Remove filter " <> Query.describe(token)}
            class="btn btn-sm"
          >
            {Query.describe(token)} <.icon name="hero-x-mark-micro" class="size-4 opacity-60" />
          </.link>
          <.link patch="/stats" aria-label="Clear all" class="link text-sm">Clear all</.link>
          <a :if={@list} href="#works" aria-label="Show the works" class="link text-sm">
            Show the works
          </a>
        </div>

        <%= if @overview do %>
          <%= if @overview["total"] == 0 do %>
            <p class="empty-state">
              {if @q == "",
                do: "No works yet. Add one in the library.",
                else: "No work passes these filters."}
            </p>
          <% else %>
            <.totals q={@q} overview={@overview} />
            <.charts q={@q} overview={@overview} bucket={@bucket} />
          <% end %>
        <% end %>

        <.selection :if={@list} q={@q} list={@list} offset={@offset} />

        <div :if={@activity && @overview["total"] > 0} class="max-w-3xl space-y-4">
          <.activity activity={@activity} />
        </div>
      </div>
    </Layouts.app>
    """
  end

  attr :q, :string, required: true
  attr :overview, :map, required: true

  defp totals(assigns) do
    ~H"""
    <section class="space-y-1">
      <p class="font-serif text-3xl leading-tight">
        {Format.plural(@overview["total"], "work", "works")}, {Format.plural(
          @overview["files"],
          "file",
          "files"
        )}, {Format.bytes(@overview["bytes"])}
      </p>
      <p class="opacity-70">
        {Format.plural(length(@overview["authors"]), "author", "authors")}, {Format.plural(
          length(@overview["tags"]),
          "tag",
          "tags"
        )}
      </p>
      <p class="flex flex-wrap gap-2 pt-1">
        <.link
          :for={detail <- ["tags", "year", "author"]}
          :if={@overview["without"][detail] > 0}
          patch={dash(Query.add(@q, "-has:" <> detail))}
          aria-label={"Without #{detail}: " <> Format.plural(@overview["without"][detail], "work", "works")}
          class="btn btn-sm"
        >
          Without {detail}
          <span class="tabular-nums opacity-70">{@overview["without"][detail]}</span>
        </.link>
      </p>
    </section>
    """
  end

  attr :q, :string, required: true
  attr :overview, :map, required: true
  attr :bucket, :any, required: true

  defp charts(assigns) do
    assigns = assign(assigns, top: @top, tag: List.last(Query.tag_values(assigns.q)))

    ~H"""
    <div class="grid items-start gap-x-8 gap-y-6 md:grid-cols-2">
      <.bar_chart
        title="Formats"
        bars={value_bars(@q, @overview["formats"], "format", &String.upcase/1)}
      />
      <.column_chart title="Years" bars={year_bars(@q, @overview["years"])} />
      <.bar_chart
        title="Authors by number of works"
        bars={bucket_bars(@q, @overview["authors"])}
        unit={{"author", "authors"}}
      />
      <.bar_chart
        :if={@bucket}
        title={"Authors with " <> elem(@bucket, 1)}
        bars={
          value_bars(
            @q,
            Enum.filter(@overview["authors"], &in_bucket?(&1["count"], @bucket)),
            "author-is"
          )
        }
        scroll
      />
      <.bar_chart
        title="Authors with the most works"
        bars={value_bars(@q, Enum.take(@overview["authors"], @top), "author-is")}
      />
      <.bar_chart title="Tags" bars={tag_bars(@q, @overview["tags"])} scroll>
        <p :if={tag_bars(@q, @overview["tags"]) == []} class="text-sm opacity-70">
          {if @tag, do: "No folders below #{@tag}.", else: "No tags in this selection."}
        </p>
      </.bar_chart>
      <.bar_chart
        title="Languages"
        bars={value_bars(@q, @overview["languages"], "lang") ++ missing(@q, @overview, "language")}
      />
      <.bar_chart
        title="Publishers"
        bars={
          value_bars(@q, Enum.take(@overview["publishers"], @top), "publisher-is") ++
            missing(@q, @overview, "publisher")
        }
      />
      <.bar_chart
        title="Reading status"
        bars={value_bars(@q, @overview["statuses"], "status", &String.capitalize/1)}
      />
      <.bar_chart title="Types" bars={value_bars(@q, @overview["types"], "type", &type_name/1)} />
    </div>
    """
  end

  attr :q, :string, required: true
  attr :list, :map, required: true
  attr :offset, :integer, required: true

  defp selection(assigns) do
    assigns = assign(assigns, size: Settings.page_size())

    ~H"""
    <section id="works" class="space-y-2 border-t border-base-300 pt-3">
      <div class="flex flex-wrap items-baseline justify-between gap-2">
        <h2 class="text-lg font-semibold">Works of the selection</h2>
        <a
          href={"/library?" <> URI.encode_query(q: @q)}
          aria-label="Open in library"
          class="link text-sm"
        >
          Open in library
        </a>
      </div>
      <ul aria-label="Works of the selection" class="grid gap-1">
        <li :for={work <- @list["items"]} class="flex flex-wrap gap-x-3">
          <a href={"/works/#{work["id"]}"} aria-label={work["title"]} class="link">{work["title"]}</a>
          <span class="opacity-70">{Format.author_line(work["authors"])}</span>
          <span class="tabular-nums opacity-70">{work["year"]}</span>
        </li>
      </ul>
      <nav :if={@list["total"] > @size} aria-label="Pages" class="flex items-center gap-3 text-sm">
        <.link
          :if={@offset > 0}
          patch={dash(@q, offset: max(@offset - @size, 0))}
          aria-label="Previous page"
          class="btn btn-sm"
        >
          Previous
        </.link>
        <span class="tabular-nums">
          {@offset + 1}–{@offset + length(@list["items"])} of {@list["total"]}
        </span>
        <.link
          :if={@offset + @size < @list["total"]}
          patch={dash(@q, offset: @offset + @size)}
          aria-label="Next page"
          class="btn btn-sm"
        >
          Next
        </.link>
      </nav>
    </section>
    """
  end

  attr :activity, :map, required: true

  defp activity(assigns) do
    assigns = assign(assigns, months: months(assigns.activity))
    assigns = assign(assigns, most: Enum.max([1 | Enum.map(assigns.months, &elem(&1, 1))]))

    ~H"""
    <%= if empty?(@activity) do %>
      <p class="empty-state">
        Nothing read yet. Set a book to Read on its page and it shows up here.
      </p>
    <% else %>
      <p class="opacity-70">
        {@activity["readStatus"]["read"]} read, {@activity["readStatus"]["reading"]} reading, {@activity[
          "readStatus"
        ]["unread"]} unread
      </p>

      <section :if={@months != []} class="space-y-2 border-t border-base-300 pt-3">
        <h2 class="text-lg font-semibold">Finished by month</h2>
        <ul aria-label="Finished by month" class="grid gap-1">
          <li
            :for={{month, count} <- @months}
            class="grid grid-cols-[5rem_1fr_2rem] items-center gap-3"
          >
            <span class="tabular-nums">{month}</span>
            <span class="block h-3 rounded bg-base-200" aria-hidden="true">
              <span
                class="block h-full rounded bg-primary"
                style={"width: #{count / @most * 100}%"}
              ></span>
            </span>
            <span class="text-right tabular-nums">{count}</span>
          </li>
        </ul>
      </section>

      <p :if={@activity["readWithoutDate"] > 0} class="opacity-70">
        {Format.plural(@activity["readWithoutDate"], "book", "books")} {if @activity[
                                                                             "readWithoutDate"
                                                                           ] == 1,
                                                                           do: "is",
                                                                           else: "are"} marked as read without a date. Set {if @activity[
                                                                                                                                 "readWithoutDate"
                                                                                                                               ] ==
                                                                                                                                 1,
                                                                                                                               do:
                                                                                                                                 "it",
                                                                                                                               else:
                                                                                                                                 "them"} to Read again to date {if @activity[
                                                                                                                                                                     "readWithoutDate"
                                                                                                                                                                   ] ==
                                                                                                                                                                     1,
                                                                                                                                                                   do:
                                                                                                                                                                     "it",
                                                                                                                                                                   else:
                                                                                                                                                                     "them"}.
      </p>

      <section :if={@activity["reading"] != []} class="space-y-2 border-t border-base-300 pt-3">
        <h2 class="text-lg font-semibold">Reading</h2>
        <.works items={@activity["reading"]} label="Reading" />
      </section>
      <section :if={@activity["recent"] != []} class="space-y-2 border-t border-base-300 pt-3">
        <h2 class="text-lg font-semibold">Recently read</h2>
        <.works items={@activity["recent"]} label="Recently read" />
      </section>
    <% end %>
    """
  end
end
