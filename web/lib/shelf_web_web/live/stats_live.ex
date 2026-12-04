defmodule ShelfWebWeb.StatsLive do
  @moduledoc "The library in numbers and what was read. The server counts; this page lays the numbers out."
  use ShelfWebWeb, :live_view

  alias ShelfWeb.{Format, Rpc}

  @impl true
  def mount(_params, _session, socket) do
    socket = assign(socket, page_title: "Statistics", stats: nil, error: nil)

    case Rpc.call("stats", %{}) do
      {:ok, stats} -> {:ok, assign(socket, stats: stats)}
      {:error, {kind, message}} -> {:ok, assign(socket, error: Format.error_text(kind, message))}
    end
  end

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
    assigns = assign(assigns, months: if(assigns.stats, do: months(assigns.stats), else: []))
    assigns = assign(assigns, most: Enum.max([1 | Enum.map(assigns.months, &elem(&1, 1))]))

    ~H"""
    <Layouts.app flash={@flash}>
      <div class="mx-auto max-w-3xl space-y-4">
        <h1 class="text-2xl font-semibold">Statistics</h1>
        <p :if={@error} role="alert" class="alert alert-error">{@error}</p>

        <%= if @stats do %>
          <section :if={@stats["works"] > 0} class="space-y-1 pb-2">
            <p class="font-serif text-3xl leading-tight">
              {Format.plural(@stats["works"], "work", "works")}, {Format.plural(
                @stats["files"],
                "file",
                "files"
              )}, {Format.bytes(@stats["bytes"])}
            </p>
            <p class="opacity-70">
              {Format.plural(@stats["authors"], "author", "authors")}, {Format.plural(
                @stats["tags"],
                "tag",
                "tags"
              )}
            </p>
            <p :if={@stats["formats"] != []} class="opacity-70">
              {@stats["formats"] |> Enum.map(&"#{&1["format"]} #{&1["files"]}") |> Enum.join(", ")}
            </p>
            <p :if={@stats["languages"] != []} class="opacity-70">
              {@stats["languages"] |> Enum.map(&"#{&1["language"]} #{&1["works"]}") |> Enum.join(", ")}
            </p>
          </section>

          <%= if empty?(@stats) do %>
            <p class="empty-state">
              Nothing read yet. Set a book to Read on its page and it shows up here.
            </p>
          <% else %>
            <p class="opacity-70">
              {@stats["readStatus"]["read"]} read, {@stats["readStatus"]["reading"]} reading, {@stats[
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

            <p :if={@stats["readWithoutDate"] > 0} class="opacity-70">
              {Format.plural(@stats["readWithoutDate"], "book", "books")} {if @stats[
                                                                                "readWithoutDate"
                                                                              ] == 1,
                                                                              do: "is",
                                                                              else: "are"} marked as read without a date. Set {if @stats[
                                                                                                                                    "readWithoutDate"
                                                                                                                                  ] ==
                                                                                                                                    1,
                                                                                                                                  do:
                                                                                                                                    "it",
                                                                                                                                  else:
                                                                                                                                    "them"} to Read again to date {if @stats[
                                                                                                                                                                        "readWithoutDate"
                                                                                                                                                                      ] ==
                                                                                                                                                                        1,
                                                                                                                                                                      do:
                                                                                                                                                                        "it",
                                                                                                                                                                      else:
                                                                                                                                                                        "them"}.
            </p>

            <section :if={@stats["reading"] != []} class="space-y-2 border-t border-base-300 pt-3">
              <h2 class="text-lg font-semibold">Reading</h2>
              <.works items={@stats["reading"]} label="Reading" />
            </section>
            <section :if={@stats["recent"] != []} class="space-y-2 border-t border-base-300 pt-3">
              <h2 class="text-lg font-semibold">Recently read</h2>
              <.works items={@stats["recent"]} label="Recently read" />
            </section>
          <% end %>
        <% end %>
      </div>
    </Layouts.app>
    """
  end
end
