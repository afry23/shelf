defmodule ShelfWebWeb.JobsBadge do
  @moduledoc "The link to the jobs in the header; it shows how many run. Updated by `ShelfWebWeb.JobsHook`."
  use ShelfWebWeb, :live_component

  alias ShelfWeb.Jobs

  @impl true
  def update(_assigns, socket) do
    running = Enum.count(Jobs.list(), &(&1.status in [:starting, :running, :cancelling]))
    {:ok, assign(socket, running: running)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <a id="jobs-link" href="/jobs" class="link link-hover">
      Jobs<span :if={@running > 0} class="badge badge-primary badge-sm ml-1">{@running} running</span>
    </a>
    """
  end
end
