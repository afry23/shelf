defmodule ShelfWeb.Upload do
  @moduledoc """
  An upload of LiveView is a temp file of the web server with a made-up name. shelf takes the format from the
  name of a file, so the file is copied to a folder of its own under the name the person's browser sent, shelf gets
  that path, and the copy is deleted afterwards.
  """

  @book_extensions ~w(.epub .pdf .mobi .azw3 .cbz .txt .md)

  def book_extensions, do: @book_extensions

  @doc """
  Calls `fun` with the path of the copy. Refuses a name that is no book file: `{:error, message}`. `fun` returns
  `{:ok, result}` or `{:error, message}`.
  """
  def with_copy(path, client_name, fun) do
    if String.downcase(Path.extname(client_name)) in @book_extensions do
      dir = Path.join(System.tmp_dir!(), "shelf_web_upload_#{System.unique_integer([:positive])}")
      File.mkdir_p!(dir)
      copy = Path.join(dir, Path.basename(client_name))

      try do
        File.cp!(path, copy)
        fun.(copy)
      after
        File.rm_rf(dir)
      end
    else
      {:error, "#{client_name} is not a book file (#{Enum.join(@book_extensions, ", ")})"}
    end
  end
end
