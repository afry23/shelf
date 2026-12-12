defmodule ShelfWeb.Query do
  @moduledoc """
  The filters of the query language (`tag:` `author:` `publisher:` `lang:` `year:` `format:` `status:` `series:` `type:`)
  as buttons: a facet adds one token to `q`, a chip removes one. shelf parses `q`; this module only builds and splits tokens.
  """

  @groups [
    {"tags", "Tags", "tag"},
    {"authors", "Authors", "author"},
    {"publishers", "Publisher", "publisher"},
    {"languages", "Language", "lang"},
    {"years", "Year", "year"},
    {"formats", "Format", "format"},
    {"statuses", "Reading status", "status"},
    {"series", "Series", "series"},
    {"types", "Type", "type"}
  ]

  @sortable ~w(tags authors publishers languages years)

  @facet_orders [
    {"", "Default"},
    {"name.asc", "Name A-Z"},
    {"name.desc", "Name Z-A"},
    {"count.desc", "Count high to low"},
    {"count.asc", "Count low to high"}
  ]

  def groups, do: @groups
  def sortable?(key), do: key in @sortable
  def facet_orders, do: @facet_orders

  @doc "The words of a query; a quoted phrase stays together (a quote inside `tag:\"a b\"` does not split it)."
  def tokens(q) do
    {words, current, _} =
      q
      |> String.graphemes()
      |> Enum.reduce({[], "", false}, fn
        "\"", {w, c, quoted} -> {w, c <> "\"", not quoted}
        ch, {w, c, false} -> if String.trim(ch) == "", do: flush(w, c), else: {w, c <> ch, false}
        ch, {w, c, true} -> {w, c <> ch, true}
      end)

    Enum.reverse(if current == "", do: words, else: [current | words])
  end

  defp flush(words, ""), do: {words, "", false}
  defp flush(words, current), do: {[current | words], "", false}

  def filter_token(field, value) do
    if value =~ ~r/[\s"]/ or String.contains?(value, "/"),
      do: ~s(#{field}:"#{String.replace(value, "\"", "")}"),
      else: "#{field}:#{value}"
  end

  @untagged "-has:tags"

  @doc "The tags that the query asks for (`tag:`, not negated), in lower case: a tag has no case."
  def tag_values(q) do
    for token <- tokens(q), value = tag_of(token, "tag:"), do: String.downcase(value)
  end

  def untagged?(q), do: @untagged in tokens(q)

  @doc "The query for one folder of the tag tree, `:untagged` or nil for all books; the other filters stay."
  def select_tag(q, choice) do
    kept = Enum.reject(tokens(q), &(&1 == @untagged or tag_of(&1, "tag:") != nil))

    token =
      case choice do
        nil -> []
        :untagged -> [@untagged]
        path -> [filter_token("tag", path)]
      end

    Enum.join(kept ++ token, " ")
  end

  @doc "The query after a tag was renamed to `to`, or deleted (nil): the filters on it and below it follow."
  def move_tags(q, from, to) do
    q
    |> tokens()
    |> Enum.flat_map(fn token ->
      {prefix, value} =
        case {tag_of(token, "tag:"), tag_of(token, "-tag:")} do
          {nil, nil} -> {nil, nil}
          {nil, value} -> {"-", value}
          {value, _} -> {"", value}
        end

      cond do
        value == nil or not below?(value, from) -> [token]
        to == nil -> []
        true -> [prefix <> filter_token("tag", move_path(value, from, to))]
      end
    end)
    |> Enum.join(" ")
  end

  @doc "True for the tag itself and every tag below it, without regard to case."
  def below?(tag, ancestor) do
    tag = String.downcase(tag)
    ancestor = String.downcase(ancestor)
    tag == ancestor or String.starts_with?(tag, ancestor <> "/")
  end

  @doc "`path` with its start `from` replaced by `to`; the path must be `below?` it."
  def move_path(path, from, to), do: to <> String.slice(path, String.length(from)..-1//1)

  defp tag_of(token, field) do
    if String.starts_with?(token, field),
      do: token |> String.replace_prefix(field, "") |> String.trim("\"")
  end

  def has?(q, token), do: token in tokens(q)
  def add(q, token), do: if(has?(q, token), do: q, else: Enum.join(tokens(q) ++ [token], " "))
  def remove(q, token), do: tokens(q) |> Enum.reject(&(&1 == token)) |> Enum.join(" ")

  @doc "`q` with every filter that starts with one of `prefixes` taken out and `token` put in."
  def replace(q, prefixes, token) do
    kept = Enum.reject(tokens(q), &String.starts_with?(&1, prefixes))
    Enum.join(kept ++ [token], " ")
  end

  @doc "\"Format: pdf\" for `format:pdf`; the token itself for anything that is not a facet filter."
  def describe(@untagged), do: "Untagged"
  def describe("has:" <> detail), do: "With " <> detail
  def describe("-has:" <> detail), do: "Without " <> detail
  def describe("author-is:" <> name), do: "Author: " <> unquoted(name)
  def describe("publisher-is:" <> name), do: "Publisher: " <> unquoted(name)

  def describe(token) do
    with [_, neg, field, value] <- Regex.run(~r/^(-?)([a-z]+):(.*)$/, token),
         {_, label, _} <- Enum.find(@groups, fn {_, _, f} -> f == field end) do
      value = Regex.replace(~r/^"(.*)"$/, value, "\\1")
      "#{if neg == "-", do: "Not ", else: ""}#{label}: #{value}"
    else
      _ -> token
    end
  end

  defp unquoted(value), do: String.trim(value, "\"")

  @doc "The order of one facet group inside `facetSort` (`authors:name.asc,tags:count.desc`)."
  def facet_order(facet_sort, key) do
    facet_sort
    |> String.split(",", trim: true)
    |> Enum.find_value("", fn part ->
      case String.split(part, ":", parts: 2) do
        [^key, order] -> order
        _ -> nil
      end
    end)
  end

  def with_facet_order(facet_sort, key, order) do
    kept =
      facet_sort
      |> String.split(",", trim: true)
      |> Enum.reject(&String.starts_with?(&1, key <> ":"))

    Enum.join(if(order == "", do: kept, else: kept ++ ["#{key}:#{order}"]), ",")
  end
end
