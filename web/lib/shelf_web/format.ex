defmodule ShelfWeb.Format do
  @moduledoc "Small helpers for showing things to people."

  def plural(1, one, _many), do: "1 #{one}"
  def plural(n, _one, many), do: "#{n} #{many}"

  @doc "The text of an rpc error for a person."
  def error_text(kind, message) when kind in [:unavailable, :timeout],
    do: "shelf is not reachable: #{message}"

  def error_text(_kind, message), do: message

  def bytes(size) when size < 1024, do: "#{size} B"

  def bytes(size), do: scale(size / 1024, ["KB", "MB", "GB"])

  defp scale(value, [_ | more]) when value >= 1024 and more != [],
    do: scale(value / 1024, more)

  defp scale(value, [unit | _]),
    do: "#{:erlang.float_to_binary(value, decimals: if(value < 10, do: 1, else: 0))} #{unit}"

  @doc "A place for people: \"Page 12\", \"Section 3\" or a general phrase."
  def place_name(locator) do
    cond do
      m = Regex.run(~r/^page=(\d+)$/, locator || "") ->
        "Page #{Enum.at(m, 1)}"

      m = Regex.run(~r{^epubcfi\(/6/(\d+)}, locator || "") ->
        section(String.to_integer(Enum.at(m, 1)))

      true ->
        "A place in the book"
    end
  end

  defp section(n) when n >= 2, do: "Section #{div(n, 2)}"
  defp section(_), do: "A place in the book"

  def author_line(authors), do: Enum.join(authors || [], ", ")

  @doc """
  The address of the reader for a file, at a place in it. A PDF location is `page=12`, an EPUB location an
  `epubcfi(...)`: `/read/{fileId}#page=12` and `/read/{fileId}#cfi=epubcfi(...)`.
  """
  def read_link(file_id, location \\ nil)
  def read_link(file_id, nil), do: "/read/" <> URI.encode(file_id, &URI.char_unreserved?/1)
  def read_link(file_id, ""), do: read_link(file_id, nil)

  def read_link(file_id, "epubcfi(" <> _ = location),
    do: read_link(file_id) <> "#cfi=" <> location

  def read_link(file_id, location), do: read_link(file_id) <> "#" <> location

  @doc "Splits a snippet of the search into `{text, hit?}` parts; shelf marks a hit as [word]."
  def snippet_parts(snippet) do
    Regex.split(~r/\[([^\]]+)\]/, snippet, include_captures: true, trim: true)
    |> Enum.map(fn part ->
      case Regex.run(~r/^\[([^\]]+)\]$/, part) do
        [_, word] -> {word, true}
        _ -> {part, false}
      end
    end)
  end
end
