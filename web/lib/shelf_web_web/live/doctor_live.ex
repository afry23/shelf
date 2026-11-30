defmodule ShelfWebWeb.DoctorLive do
  @moduledoc "The health check of the library: what is broken or incomplete, and the command that fixes it. Nothing is written."
  use ShelfWebWeb, :live_view

  alias ShelfWeb.{Format, Rpc}

  @impl true
  def mount(_params, _session, socket) do
    socket = assign(socket, page_title: "Health check", report: nil, error: nil)

    case Rpc.call("doctor", %{}, timeout: 120_000) do
      {:ok, report} -> {:ok, assign(socket, report: report)}
      {:error, {kind, message}} -> {:ok, assign(socket, error: Format.error_text(kind, message))}
    end
  end

  defp healthy?(r), do: r["errors"] + r["warnings"] + r["notes"] == 0

  defp label("error"), do: "Error"
  defp label("warning"), do: "Warning"
  defp label(_), do: "Note"

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="mx-auto max-w-3xl space-y-4">
        <h1 class="text-2xl font-semibold">Health check</h1>
        <p :if={@error} role="alert" class="alert alert-error">{@error}</p>

        <%= if @report do %>
          <%= if healthy?(@report) do %>
            <p>
              {Format.plural(@report["works"], "work", "works")} checked: no errors, no warnings, no notes.
            </p>
          <% else %>
            <p>
              {Format.plural(@report["errors"], "error", "errors")}, {Format.plural(
                @report["warnings"],
                "warning",
                "warnings"
              )}, {Format.plural(@report["notes"], "note", "notes")} in {Format.plural(
                @report["works"],
                "work",
                "works"
              )}
            </p>
            <ul aria-label="Findings" class="grid gap-3">
              <li
                :for={check <- Enum.reject(@report["checks"], &(&1["status"] == "ok"))}
                class="grid gap-1 rounded border border-base-300 p-3"
              >
                <h2 class="font-semibold">
                  <span class="badge badge-sm">{label(check["status"])}</span>
                  {check["summary"]} ({check["count"]})
                </h2>
                <ul :if={check["examples"] != []} class="text-sm">
                  <li :for={e <- check["examples"]}>
                    {e["title"]}<span :if={e["detail"]} class="opacity-70"> – {e["detail"]}</span>
                  </li>
                </ul>
                <p :if={check["hint"]} class="text-sm opacity-70">{check["hint"]}</p>
              </li>
            </ul>
          <% end %>
        <% end %>
      </div>
    </Layouts.app>
    """
  end
end
