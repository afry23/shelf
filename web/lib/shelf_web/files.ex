defmodule ShelfWeb.Files do
  @moduledoc "Reading a file of the library on the server: the path comes from shelf and must lie inside the library."

  alias ShelfWeb.{Rpc, Settings}

  @max_text 20_000_000

  @doc "The text of a file (an article), or `{:error, message}`."
  def read_text(file_id) do
    with {:ok, %{"path" => path}} <- resolve(file_id),
         root = Path.expand(Settings.library()),
         full = Path.expand(path, root),
         true <-
           String.starts_with?(full, root <> "/") or {:error, "the file is outside the library"},
         {:ok, %File.Stat{type: :regular, size: size}} when size <= @max_text <-
           File.stat(full),
         {:ok, text} <- File.read(full) do
      {:ok, text}
    else
      {:error, {_, message}} -> {:error, message}
      {:error, message} when is_binary(message) -> {:error, message}
      _ -> {:error, "The article could not be loaded."}
    end
  end

  defp resolve(file_id), do: Rpc.call("files.resolve", %{"id" => file_id})
end
