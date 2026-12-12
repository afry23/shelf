defmodule ShelfWeb.Drive do
  @moduledoc """
  Upload to Drive (F-APP-27): a file of a work is copied into a folder of a cloud remote with the person's own
  `rclone`. The app holds no credentials, they stay in the config of rclone. shelf only says where the file is.
  """

  alias ShelfWeb.{Files, Settings}

  # A server that does not answer ends the run; a password of the rclone config is never asked for.
  @flags ["--ask-password=false", "--contimeout", "30s", "--timeout", "60s", "--retries", "1"]

  @doc "True when the settings name the remote folder."
  def configured?, do: Settings.drive().remote not in [nil, ""]

  @doc "The file that the button of the work sends: a book file, EPUB before PDF before the others."
  def preferred(files) do
    books = Enum.filter(files, &(&1["role"] == "book"))

    Enum.find(books, &(&1["format"] == "epub")) ||
      Enum.find(books, &(&1["format"] == "pdf")) ||
      List.first(books)
  end

  @doc """
  Copies one file to the remote, at the place it has in the library. Answers `{:ok, destination}` or
  `{:error, message}`.
  """
  def upload_file(file) do
    with {:ok, path} <- Files.path(file["id"]) do
      destination = destination(path)

      case run(["copyto", path, destination | @flags]) do
        {:ok, {_, 0}} -> {:ok, destination}
        {:ok, {output, status}} -> {:error, "The upload failed: #{reason(output, status)}"}
        {:error, message} -> {:error, message}
      end
    end
  end

  defp destination(path) do
    remote = Settings.drive().remote
    separator = if String.ends_with?(remote, [":", "/"]), do: "", else: "/"
    remote <> separator <> Path.relative_to(path, Path.expand(Settings.library()))
  end

  # A list of arguments, never a command line: no shell reads the name of a file.
  defp run(arguments) do
    command = Application.fetch_env!(:shelf_web, :rclone)
    {:ok, System.cmd(command, arguments, stderr_to_stdout: true)}
  rescue
    error in ErlangError ->
      case error.original do
        :enoent -> {:error, "rclone was not found on the server (https://rclone.org)."}
        other -> {:error, "rclone could not be started (#{inspect(other)})."}
      end
  end

  # rclone says the reason last.
  defp reason(output, status) do
    output
    |> String.split("\n", trim: true)
    |> List.last()
    |> case do
      nil -> "rclone ended with exit code #{status}"
      line -> String.slice(line, 0, 300)
    end
  end
end
