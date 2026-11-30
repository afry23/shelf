defmodule ShelfWebWeb.ExportController do
  @moduledoc "Downloads that shelf builds as text: the Markdown export of a work and its citation in a format."
  use ShelfWebWeb, :controller

  alias ShelfWeb.Rpc

  def markdown(conn, %{"id" => id}),
    do: download(conn, Rpc.call("works.export", %{"id" => id}), "text/markdown")

  def citation(conn, %{"id" => id, "format" => format}),
    do:
      download(conn, Rpc.call("works.citation", %{"id" => id, "format" => format}), "text/plain")

  defp download(conn, {:ok, %{"fileName" => name, "content" => content}}, type) do
    safe = String.replace(name, ~r/[^\w.\- ]/u, "_")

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
