defmodule ShelfWebWeb.Auth do
  @moduledoc """
  The access token. When `server.token` is set, a request needs one of:

    * the session cookie that `?token=` or the login form sets,
    * `Authorization: Bearer <token>`.

  Without a token (loopback only) nothing is checked. The token is compared in constant time.
  """
  import Plug.Conn
  import Phoenix.Controller, only: [redirect: 2]

  alias ShelfWeb.Settings

  @session_key "shelf_auth"

  @doc "`on_fail: :redirect` sends a browser to the login form; `:status` answers 401."
  def init(opts), do: Keyword.get(opts, :on_fail, :redirect)

  def call(conn, on_fail) do
    case Settings.token() do
      nil -> conn
      token -> check(conn, token, on_fail)
    end
  end

  defp check(conn, token, on_fail) do
    cond do
      session_ok?(conn, token) ->
        conn

      bearer_ok?(conn, token) ->
        conn

      query_ok?(conn, token) ->
        sign_in(conn, token) |> redirect(to: strip_token(conn)) |> halt()

      on_fail == :status ->
        conn
        |> put_resp_header("www-authenticate", "Bearer")
        |> send_resp(401, "token required")
        |> halt()

      true ->
        conn |> redirect(to: "/login") |> halt()
    end
  end

  @doc "True when the given text is the token."
  def matches?(token, given) when is_binary(token) and is_binary(given) do
    # Hashing first makes the comparison independent of the lengths.
    Plug.Crypto.secure_compare(digest(token), digest(given))
  end

  def matches?(_, _), do: false

  @doc "Remembers the sign-in in the session."
  def sign_in(conn, token), do: put_session(conn, @session_key, digest(token))

  @doc "LiveView hook: a socket without the sign-in goes back to the login form."
  def on_mount(:require, _params, session, socket) do
    case Settings.token() do
      nil ->
        {:cont, socket}

      token ->
        if session_value_ok?(session[@session_key], token),
          do: {:cont, socket},
          else: {:halt, Phoenix.LiveView.redirect(socket, to: "/login")}
    end
  end

  defp session_ok?(conn, token), do: session_value_ok?(get_session(conn, @session_key), token)

  defp session_value_ok?(value, token) when is_binary(value),
    do: Plug.Crypto.secure_compare(value, digest(token))

  defp session_value_ok?(_, _), do: false

  defp bearer_ok?(conn, token) do
    case get_req_header(conn, "authorization") do
      [<<scheme::binary-size(6), " ", given::binary>>] ->
        String.downcase(scheme) == "bearer" and matches?(token, given)

      _ ->
        false
    end
  end

  defp query_ok?(conn, token) do
    conn = fetch_query_params(conn)
    matches?(token, conn.query_params["token"])
  end

  defp strip_token(conn) do
    rest = conn.query_params |> Map.delete("token") |> URI.encode_query()
    if rest == "", do: conn.request_path, else: conn.request_path <> "?" <> rest
  end

  defp digest(text), do: :crypto.hash(:sha256, text) |> Base.encode16(case: :lower)
end
