defmodule ShelfWebWeb.JobsHook do
  @moduledoc "Keeps the badge of the jobs in the header up to date in every LiveView."
  import Phoenix.LiveView

  def on_mount(:default, _params, _session, socket) do
    if connected?(socket) do
      ShelfWeb.Jobs.subscribe()

      {:cont,
       attach_hook(socket, :jobs_badge, :handle_info, fn
         {:job, _job}, socket ->
           Phoenix.LiveView.send_update(ShelfWebWeb.JobsBadge, id: "jobs-badge")
           {:cont, socket}

         _other, socket ->
           {:cont, socket}
       end)}
    else
      {:cont, socket}
    end
  end
end
