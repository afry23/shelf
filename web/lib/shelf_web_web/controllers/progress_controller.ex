defmodule ShelfWebWeb.ProgressController do
  @moduledoc """
  The place in a file, posted by the reader when the page is left (a request that survives the page; the socket may
  be gone). While a person reads, the place goes over the socket.
  """
  use ShelfWebWeb, :controller

  alias ShelfWeb.Rpc

  def create(conn, %{"id" => id, "locator" => locator})
      when is_binary(locator) and locator != "" do
    case Rpc.call("files.progress", %{"id" => id, "locator" => locator}) do
      {:ok, _} ->
        send_resp(conn, 204, "")

      {:error, {:not_found, _}} ->
        send_resp(conn, 404, "not found")

      {:error, {:invalid, message}} ->
        send_resp(conn, 400, message)

      {:error, {kind, _}} when kind in [:unavailable, :timeout] ->
        send_resp(conn, 503, "shelf is not reachable")

      {:error, {_, message}} ->
        send_resp(conn, 502, message)
    end
  end

  def create(conn, _params), do: send_resp(conn, 400, "locator is required")
end
