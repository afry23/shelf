defmodule ShelfWebWeb.JobsLive do
  @moduledoc "The long runs of shelf: phase, progress, time left, cancel, and the result or the errors."
  use ShelfWebWeb, :live_view

  alias ShelfWeb.{Format, Jobs}

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, page_title: "Jobs", jobs: Jobs.list(), error: nil)}
  end

  @impl true
  def handle_info({:job, _job}, socket), do: {:noreply, assign(socket, jobs: Jobs.list())}
  def handle_info(_other, socket), do: {:noreply, socket}

  @impl true
  def handle_event("cancel", %{"id" => id}, socket) do
    case Jobs.cancel(id) do
      :ok ->
        {:noreply, assign(socket, error: nil)}

      {:error, {kind, message}} ->
        {:noreply, assign(socket, error: Format.error_text(kind, message), jobs: Jobs.list())}
    end
  end

  defp running?(job), do: job.status in [:starting, :running, :cancelling]

  defp status_text(%{status: :starting}), do: "Starting"
  defp status_text(%{status: :running}), do: "Running"
  defp status_text(%{status: :cancelling}), do: "Stopping"
  defp status_text(%{status: :done}), do: "Done"
  defp status_text(%{status: :cancelled}), do: "Cancelled"

  defp status_text(%{status: :failed, exit_status: code}) when is_integer(code),
    do: "Failed (exit #{code})"

  defp status_text(%{status: :failed}), do: "Failed"

  defp time_left(nil), do: nil
  defp time_left(ms) when ms < 1_000, do: "less than a second left"
  defp time_left(ms) when ms < 60_000, do: "about #{round(ms / 1_000)} s left"
  defp time_left(ms), do: "about #{round(ms / 60_000)} min left"

  defp started(job), do: Calendar.strftime(job.started_at, "%H:%M:%S") <> " UTC"

  # The numbers of a result, e.g. "works 2, files 2".
  defp facts(nil), do: nil

  defp facts(result) do
    result
    |> Enum.filter(fn {key, value} -> is_number(value) and key != "interrupted" end)
    |> Enum.sort()
    |> Enum.map_join(", ", fn {key, value} -> "#{key} #{value}" end)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="mx-auto max-w-3xl space-y-4">
        <h1 class="text-2xl font-semibold">Jobs</h1>
        <p :if={@error} role="alert" class="alert alert-error">{@error}</p>

        <section :if={@jobs == []} class="empty-state">
          <h2 class="text-lg font-semibold">No jobs yet</h2>
          <p class="opacity-70">
            A reindex, a scan, an import, the embeddings, the covers and the install of the model show up here while they run.
          </p>
        </section>

        <ul :if={@jobs != []} aria-label="Jobs" class="grid gap-3">
          <li :for={job <- @jobs} id={job.id} class="grid gap-1 rounded border border-base-300 p-4">
            <div class="flex flex-wrap items-center gap-x-3">
              <h2 class="text-lg font-semibold">{job.label}</h2>
              <span class="badge">{status_text(job)}</span>
              <span class="text-sm opacity-70">Started {started(job)}</span>
              <button
                :if={job.status in [:starting, :running]}
                type="button"
                class="btn btn-sm ml-auto"
                phx-click="cancel"
                phx-value-id={job.id}
                aria-label={"Cancel #{job.label}"}
              >
                Cancel
              </button>
            </div>

            <div :if={job.phase && running?(job)} class="grid gap-1">
              <progress
                class="progress progress-primary w-full"
                value={job.done}
                max={max(job.total, 1)}
                aria-label={"Progress of #{job.label}"}
              ></progress>
              <p class="text-sm">
                {job.phase}: {job.done} of {job.total}
                <span :if={time_left(job.eta_ms)} class="opacity-70"> · {time_left(job.eta_ms)}</span>
              </p>
            </div>

            <p :if={facts(job.result) not in [nil, ""]} class="text-sm">{facts(job.result)}</p>
            <ul :if={job.messages != [] and not running?(job)} class="text-sm opacity-80">
              <li :for={message <- job.messages} class="break-all">{message}</li>
            </ul>
          </li>
        </ul>
      </div>
    </Layouts.app>
    """
  end
end
