defmodule ShelfWebWeb.UploadComponents do
  @moduledoc """
  The place where a file is dropped or chosen. It shows the chosen file as a spine with its format, how far it is
  sent, and what is wrong with it. The view handles the remove button with `cancel_event` (value `ref`).
  """
  use Phoenix.Component

  import ShelfWebWeb.CoreComponents, only: [icon: 1]

  alias ShelfWeb.Format

  attr :upload, :any, required: true, doc: "the upload of `allow_upload`, e.g. `@uploads.file`"
  attr :label, :string, required: true, doc: "the accessible name of the file input"
  attr :hint, :string, default: nil, doc: "what files are taken, e.g. the formats"
  attr :cancel_event, :string, default: "cancel_upload"

  def upload_zone(assigns) do
    ~H"""
    <div class="upload-zone" phx-drop-target={@upload.ref} data-filled={@upload.entries != []}>
      <label class={["upload-pick", @upload.entries != [] && "hidden"]}>
        <.live_file_input upload={@upload} aria-label={@label} class="sr-only" />
        <.icon name="hero-arrow-up-tray" class="size-7 text-primary" />
        <span class="font-medium">
          Drop a file here or
          <span class="text-primary underline underline-offset-4">choose one</span>
        </span>
        <span class="text-sm opacity-70">
          {@hint} Up to {limit(@upload)}.
        </span>
      </label>

      <div :for={entry <- @upload.entries} class="upload-file">
        <span class="upload-spine" aria-hidden="true">{extension(entry.client_name)}</span>
        <div class="min-w-0 flex-1 space-y-1">
          <p class="truncate font-medium" title={entry.client_name}>{entry.client_name}</p>
          <p class="text-sm opacity-70">
            {Format.bytes(entry.client_size)}
            <span :if={entry.progress == 100 and entry.valid?}>, ready</span>
          </p>
          <progress
            :if={entry.progress > 0 and entry.progress < 100}
            class="progress progress-primary h-1.5 w-full"
            value={entry.progress}
            max="100"
            aria-label={"Sending #{entry.client_name}"}
          />
          <p :for={err <- upload_errors(@upload, entry)} role="alert" class="text-sm text-error">
            {error_text(err, @upload)}
          </p>
        </div>
        <button
          type="button"
          class="btn btn-ghost btn-sm btn-square"
          phx-click={@cancel_event}
          phx-value-ref={entry.ref}
          aria-label={"Remove #{entry.client_name}"}
          title="Remove the file"
        >
          <.icon name="hero-x-mark" class="size-5" />
        </button>
      </div>

      <p :for={err <- upload_errors(@upload)} role="alert" class="px-4 pb-3 text-sm text-error">
        {error_text(err, @upload)}
      </p>
    </div>
    """
  end

  # 2 GB rather than 2.0 GB.
  defp limit(upload), do: upload.max_file_size |> Format.bytes() |> String.replace(".0 ", " ")

  defp extension(name) do
    case Path.extname(name) do
      "." <> ext when ext != "" -> String.slice(ext, 0, 4)
      _ -> "file"
    end
  end

  defp error_text(:too_large, upload),
    do: "The file is larger than #{limit(upload)}."

  defp error_text(:too_many_files, _upload),
    do: "One file at a time: remove the chosen file first."

  defp error_text(:not_accepted, _upload), do: "This kind of file is not taken."
  defp error_text(:external_client_failure, _upload), do: "The file could not be sent. Try again."
  defp error_text(other, _upload), do: "The file could not be sent (#{other})."
end
