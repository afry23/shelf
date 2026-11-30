defmodule ShelfWebWeb.ExportController do
  @moduledoc "Downloads that shelf builds as text: the Markdown export of a work and its citation in a format."
  use ShelfWebWeb, :controller

  alias ShelfWeb.Rpc

  def markdown(conn, %{"id" => id}),
    do: download(conn, Rpc.call("works.export", %{"id" => id}), "text/markdown")

  def citation(conn, %{"id" => id, "format" => format}),
    do:
      download(conn, Rpc.call("works.citation", %{"id" => id, "format" => format}), "text/plain")

  @doc """
  The highlights and notes of all works (or of those that match `q`): one file as it is, several files as a zip.
  """
  def notes(conn, params) do
    format = params["format"] || "markdown"

    args =
      %{"format" => format}
      |> then(&if(params["q"] in [nil, ""], do: &1, else: Map.put(&1, "q", params["q"])))

    case Rpc.call("annotations.export", args, timeout: 120_000) do
      {:ok, %{"files" => []}} ->
        send_resp(conn, 404, "no highlights or notes to export")

      {:ok, %{"files" => [file]}} ->
        download(
          conn,
          {:ok, file},
          if(format == "markdown", do: "text/markdown", else: "text/csv")
        )

      {:ok, %{"files" => files}} ->
        entries = for f <- files, do: {String.to_charlist(safe_name(f["fileName"])), f["content"]}
        {:ok, {_name, zip}} = :zip.create(~c"notes.zip", entries, [:memory])

        conn
        |> put_resp_content_type("application/zip")
        |> put_resp_header("content-disposition", ~s(attachment; filename="notes.zip"))
        |> send_resp(200, zip)

      other ->
        download(conn, other, "text/plain")
    end
  end

  defp safe_name(name), do: String.replace(name, ~r/[^\w.\- ]/u, "_")

  defp download(conn, {:ok, %{"fileName" => name, "content" => content}}, type) do
    safe = safe_name(name)

    conn
    |> put_resp_content_type(type)
    |> put_resp_header("content-disposition", ~s(attachment; filename="#{safe}"))
    |> put_resp_header("x-content-type-options", "nosniff")
    |> send_resp(200, content)
  end

  defp download(conn, {:ok, _}, _), do: send_resp(conn, 404, "not found")
  defp download(conn, {:error, {:not_found, _}}, _), do: send_resp(conn, 404, "not found")
  defp download(conn, {:error, {:invalid, message}}, _), do: send_resp(conn, 400, message)

  defp download(conn, {:error, {kind, _}}, _) when kind in [:unavailable, :timeout],
    do: send_resp(conn, 503, "shelf is not reachable")

  defp download(conn, {:error, {_, message}}, _), do: send_resp(conn, 502, message)
end
