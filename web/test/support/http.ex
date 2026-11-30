defmodule ShelfWeb.Http do
  @moduledoc "Plain requests against the endpoint, for the steps that look at status, headers and bytes."

  import Plug.Conn

  @endpoint ShelfWebWeb.Endpoint

  def get(path, headers \\ []) do
    conn =
      Enum.reduce(headers, Phoenix.ConnTest.build_conn(), fn {k, v}, c ->
        put_req_header(c, k, v)
      end)

    Phoenix.ConnTest.dispatch(conn, @endpoint, :get, path)
  end

  def header(conn, name), do: conn |> get_resp_header(name) |> List.first()

  @doc "Changes the settings for the rest of the test."
  def with_settings(fun) do
    old = ShelfWeb.Settings.all()
    ShelfWeb.Settings.put(fun.(old))
    ExUnit.Callbacks.on_exit(fn -> ShelfWeb.Settings.put(old) end)
  end

  def with_token(token) do
    old = ShelfWeb.Settings.all()
    ShelfWeb.Settings.put(put_in(old.server.token, token))
    ExUnit.Callbacks.on_exit(fn -> ShelfWeb.Settings.put(old) end)
  end

  def with_library(dir) do
    old = ShelfWeb.Settings.all()
    ShelfWeb.Settings.put(put_in(old.shelf.library, dir))
    ExUnit.Callbacks.on_exit(fn -> ShelfWeb.Settings.put(old) end)
  end
end
