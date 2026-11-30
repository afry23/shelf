defmodule ShelfWebWeb.SessionController do
  use ShelfWebWeb, :controller

  alias ShelfWeb.Settings
  alias ShelfWebWeb.Auth

  def new(conn, _params), do: render(conn, :new, error: nil)

  def create(conn, %{"token" => given}) do
    case Settings.token() do
      nil ->
        redirect(conn, to: "/")

      token ->
        if Auth.matches?(token, given) do
          conn |> Auth.sign_in(token) |> redirect(to: "/")
        else
          conn |> put_status(401) |> render(:new, error: "Wrong token")
        end
    end
  end

  def create(conn, _params), do: conn |> put_status(401) |> render(:new, error: "Wrong token")
end
