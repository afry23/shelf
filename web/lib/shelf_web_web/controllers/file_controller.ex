defmodule ShelfWebWeb.FileController do
  @moduledoc """
  Serves book files, covers and article images.

  The path never comes from the browser: it comes from the rpc call (`files.resolve`, `files.cover`,
  `files.resolveAsset`), and it must lie inside the library. Files go out with HTTP ranges and an ETag.
  """
  use ShelfWebWeb, :controller

  alias ShelfWeb.{Rpc, Settings}

  def file(conn, %{"id" => id}),
    do:
      serve(conn, Rpc.call("files.resolve", %{"id" => id}),
        download: conn.params["download"] == "true"
      )

  def cover(conn, %{"id" => id}), do: serve(conn, Rpc.call("files.cover", %{"id" => id}))

  def asset(conn, %{"id" => id, "name" => parts}) do
    name = Enum.join(parts, "/")

    if safe_name?(name),
      do: serve(conn, Rpc.call("files.resolveAsset", %{"id" => id, "name" => name})),
      else: send_resp(conn, 404, "not found")
  end

  # -- answering

  defp serve(conn, result, opts \\ [])

  defp serve(conn, {:ok, %{"path" => path} = info}, opts) do
    root = Path.expand(Settings.library())
    full = Path.expand(path, root)

    with true <- String.starts_with?(full, root <> "/"),
         {:ok, %File.Stat{type: :regular, size: size, mtime: mtime}} <-
           File.stat(full, time: :posix) do
      send_file_with_ranges(conn, full, size, etag(size, mtime), info, opts)
    else
      _ -> send_resp(conn, 404, "not found")
    end
  end

  defp serve(conn, {:error, {:not_found, _}}, _), do: send_resp(conn, 404, "not found")

  defp serve(conn, {:error, {kind, _}}, _) when kind in [:unavailable, :timeout],
    do: send_resp(conn, 503, "shelf is not reachable")

  defp serve(conn, {:error, {_, message}}, _), do: send_resp(conn, 502, message)
  defp serve(conn, {:ok, _}, _), do: send_resp(conn, 404, "not found")

  defp send_file_with_ranges(conn, path, size, etag, info, opts) do
    conn =
      conn
      |> put_resp_header("etag", etag)
      |> put_resp_header("accept-ranges", "bytes")
      |> put_resp_header("cache-control", "private, no-cache")
      |> put_resp_header("x-content-type-options", "nosniff")
      |> put_resp_content_type(info["contentType"] || "application/octet-stream", nil)
      |> put_disposition(info["name"], if(opts[:download], do: "attachment", else: "inline"))

    cond do
      not_modified?(conn, etag) ->
        send_resp(conn, 304, "")

      true ->
        case range(conn, size, etag) do
          :full ->
            send_file(conn, 200, path)

          {:partial, first, last} ->
            conn
            |> put_resp_header("content-range", "bytes #{first}-#{last}/#{size}")
            |> send_file(206, path, first, last - first + 1)

          :unsatisfiable ->
            conn
            |> put_resp_header("content-range", "bytes */#{size}")
            |> send_resp(416, "")
        end
    end
  end

  defp put_disposition(conn, nil, _), do: conn

  defp put_disposition(conn, name, disposition) do
    safe = name |> String.replace(~r/[^\w.\- ]/u, "_")

    put_resp_header(
      conn,
      "content-disposition",
      ~s(#{disposition}; filename="#{safe}"; filename*=UTF-8''#{URI.encode(name, &URI.char_unreserved?/1)})
    )
  end

  defp etag(size, mtime), do: ~s("#{Integer.to_string(size, 16)}-#{Integer.to_string(mtime, 16)}")

  defp not_modified?(conn, etag) do
    case get_req_header(conn, "if-none-match") do
      [value | _] ->
        value
        |> String.split(",")
        |> Enum.map(&(&1 |> String.trim() |> String.replace_prefix("W/", "")))
        |> Enum.any?(&(&1 in [etag, "*"]))

      [] ->
        false
    end
  end

  # -- ranges (RFC 9110: one range; anything unreadable is ignored)

  defp range(conn, size, etag) do
    with [header | _] <- get_req_header(conn, "range"),
         true <- if_range_ok?(conn, etag),
         {:ok, spec} <- parse_range(header) do
      resolve_range(spec, size)
    else
      _ -> :full
    end
  end

  defp if_range_ok?(conn, etag) do
    case get_req_header(conn, "if-range") do
      [] -> true
      [value | _] -> String.trim(value) == etag
    end
  end

  defp parse_range("bytes=" <> spec) do
    case Regex.run(~r/^\s*(\d*)-(\d*)\s*$/, spec) do
      [_, "", ""] ->
        :error

      [_, "", n] ->
        {:ok, {:suffix, String.to_integer(n)}}

      [_, a, ""] ->
        {:ok, {:from, String.to_integer(a)}}

      [_, a, b] ->
        if String.to_integer(a) <= String.to_integer(b),
          do: {:ok, {:span, String.to_integer(a), String.to_integer(b)}},
          else: :error

      _ ->
        :error
    end
  end

  defp parse_range(_), do: :error

  defp resolve_range(_, 0), do: :unsatisfiable
  defp resolve_range({:suffix, 0}, _size), do: :unsatisfiable
  defp resolve_range({:suffix, n}, size), do: {:partial, max(size - n, 0), size - 1}
  defp resolve_range({:from, a}, size) when a >= size, do: :unsatisfiable
  defp resolve_range({:from, a}, size), do: {:partial, a, size - 1}
  defp resolve_range({:span, a, _}, size) when a >= size, do: :unsatisfiable
  defp resolve_range({:span, a, b}, size), do: {:partial, a, min(b, size - 1)}

  defp safe_name?(name) do
    name != "" and not String.contains?(name, ["\0", "\\"]) and not String.starts_with?(name, "/") and
      ".." not in String.split(name, "/")
  end
end
