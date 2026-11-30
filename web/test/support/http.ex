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

  @doc """
  A JSON post. The test connection skips the CSRF check unless `csrf: true`, which takes it back and sends no token.
  """
  def post_json(path, body, opts \\ []) do
    conn =
      Phoenix.ConnTest.build_conn()
      |> put_req_header("content-type", "application/json")
      |> then(fn c ->
        if opts[:csrf], do: put_private(c, :plug_skip_csrf_protection, false), else: c
      end)

    Phoenix.ConnTest.dispatch(conn, @endpoint, :post, path, JSON.encode!(body))
  rescue
    e in Plug.CSRFProtection.InvalidCSRFTokenError ->
      %Plug.Conn{status: 403, resp_body: Exception.message(e)}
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
