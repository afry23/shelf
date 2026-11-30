defmodule ShelfWeb.AuthFeatureTest do
  use Cabbage.Feature, file: "auth.feature", async: false

  import PhoenixTest
  import_steps(ShelfWeb.HttpSteps)

  setup do
    {:ok, %{session: nil, answer: nil}}
  end

  defwhen ~r/^I open "(?<path>[^"]+)"$/, %{path: path}, %{session: session} do
    session =
      if session, do: visit(session, path), else: visit(Phoenix.ConnTest.build_conn(), path)

    {:ok, %{session: session}}
  end

  defwhen ~r/^I sign in with the token "(?<token>[^"]*)"$/, %{token: token}, %{session: session} do
    session = session |> fill_in("Token", with: token) |> click_button("Sign in")
    {:ok, %{session: session}}
  end

  defthen ~r/^I am sent to "(?<path>[^"]+)"$/, %{path: path}, %{session: session} do
    assert_path(session, path)
  end

  defthen ~r/^I see the library page$/, _vars, %{session: session} do
    assert_has(session, "h1", text: "Library")
  end

  defthen ~r/^I see the text "(?<text>[^"]+)"$/, %{text: text}, %{session: session} do
    assert_has(session, "[role=alert]", text: text)
  end

  defthen ~r/^a later visit of "(?<path>[^"]+)" needs no token$/, %{path: path}, %{
    session: session
  } do
    session |> visit(path) |> assert_path(path) |> assert_has("h1", text: "Library")
    :ok
  end

  defthen ~r/^I am not signed in$/, _vars, %{session: session} do
    session |> visit("/") |> assert_path("/login")
    :ok
  end
end
