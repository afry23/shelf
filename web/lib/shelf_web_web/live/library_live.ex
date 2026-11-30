defmodule ShelfWebWeb.LibraryLive do
  @moduledoc "The start page. Placeholder until the views of S5 are ported; it shows what shelf reports."
  use ShelfWebWeb, :live_view

  alias ShelfWeb.Rpc

  @impl true
  def mount(_params, _session, socket) do
    status =
      case Rpc.call("status") do
        {:ok, status} -> status
        {:error, {_kind, message}} -> {:error, message}
      end

    {:ok, assign(socket, page_title: "Library", status: status)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <h1 class="text-2xl font-semibold">Library</h1>
      <%= case @status do %>
        <% {:error, message} -> %>
          <p role="alert" class="text-error">shelf is not reachable: {message}</p>
        <% status -> %>
          <p id="library-status">
            {status["works"]} works, {status["files"]} files (shelf {status["version"]})
          </p>
      <% end %>
    </Layouts.app>
    """
  end
end
