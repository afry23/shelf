defmodule ShelfWeb.Markdown do
  @moduledoc """
  Markdown to HTML that is safe to put in a page: the text is converted with Earmark (raw HTML in the text is
  escaped), then the result goes through the scrubber of `html_sanitize_ex` for Markdown, which keeps only the tags
  that Markdown makes. Images are dealt with after that: a note has none, an article keeps the ones that were saved
  next to it (`images/<name>`, served from the library) and shows the description of every other image, so that
  nothing is loaded from the site an article came from.

  The tables of an article and the paragraphs that hold only images are marked (`article-table`, `article-image`):
  the stylesheet gives them the whole width, while the text keeps a comfortable line.
  """

  @doc "The HTML of a note, as `Phoenix.HTML.safe()`."
  def note(text), do: text |> html(breaks: true) |> images(nil) |> Phoenix.HTML.raw()

  @doc "The HTML of an article of the file with this ID."
  def article(text, file_id),
    do: text |> html([]) |> images(file_id) |> wide() |> Phoenix.HTML.raw()

  defp html(text, opts) do
    case Earmark.as_html(text, Keyword.merge([gfm: true, breaks: false], opts)) do
      {_, html, _} -> HtmlSanitizeEx.markdown_html(html)
    end
  end

  defp images(html, file_id) do
    Regex.replace(~r/<img\b[^>]*>/i, html, fn tag ->
      src = attribute(tag, "src")
      alt = attribute(tag, "alt") || ""

      case file_id && Regex.run(~r{^images/([^/]+)$}, src || "") do
        [_, name] ->
          ~s(<img src="/files/#{URI.encode(file_id, &URI.char_unreserved?/1)}/assets/#{URI.encode(name, &URI.char_unreserved?/1)}" alt="#{alt}" loading="lazy">)

        _ ->
          alt
      end
    end)
  end

  # Runs after the scrubber, which would take the classes away. HTML in the text is escaped, so every tag is ours.
  defp wide(html) do
    html
    |> String.replace("<table>", ~s(<div class="article-table"><table>))
    |> String.replace("</table>", "</table></div>")
    |> String.replace(
      ~r{<p>(?=(?:\s*(?:<a\b[^>]*>\s*)?<img\b[^>]*>(?:\s*</a>)?(?:\s*<br ?/?>)?)+\s*</p>)},
      ~s(<p class="article-image">)
    )
  end

  defp attribute(tag, name) do
    case Regex.run(~r/\b#{name}\s*=\s*"([^"]*)"/i, tag) do
      [_, value] -> value
      _ -> nil
    end
  end
end
