defmodule ShelfWebWeb.HealthController do
  use ShelfWebWeb, :controller

  def show(conn, _params), do: text(conn, "ok")
end
