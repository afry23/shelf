defmodule ShelfWeb.FileSteps do
  @moduledoc "Steps for the features that send a file of a work somewhere: the files and where shelf says they are."
  use Cabbage.Feature

  import ShelfWeb.ShelfFixtures

  defgiven ~r/^the work "(?<id>[^"]+)" has only the files "(?<names>[^"]+)"$/,
           %{id: id, names: names},
           _state do
    files =
      for name <- String.split(names, ", ") do
        %{
          "id" => id <> "~" <> name,
          "name" => name,
          "format" => name |> Path.extname() |> String.trim_leading("."),
          "sizeBytes" => 5000,
          "pages" => nil,
          "progress" => nil,
          "role" => "book"
        }
      end

    works = ShelfWeb.FileSteps.fixtures()["works"]
    put_fixture("works", put_in(works[id]["files"], files))
    :ok
  end

  defgiven ~r/^the files of the work "(?<id>[^"]+)" are in the library$/, %{id: id}, _state do
    dir = tmp_dir("files")
    ShelfWeb.Http.with_library(dir)

    for file <- ShelfWeb.FileSteps.fixtures()["works"][id]["files"] do
      path = Path.join(dir, file["name"])
      File.write!(path, "content of " <> file["name"])
      ShelfWeb.FileSteps.resolve(file, path)
    end

    {:ok, %{library: dir}}
  end

  defgiven ~r/^shelf resolves the file of the work "(?<id>[^"]+)" to a path outside the library$/,
           %{id: id},
           _state do
    ShelfWeb.Http.with_library(tmp_dir("files"))
    outside = Path.join(tmp_dir("outside"), "secret.epub")
    File.write!(outside, "secret")
    [file] = ShelfWeb.FileSteps.fixtures()["works"][id]["files"]
    ShelfWeb.FileSteps.resolve(file, outside)
    :ok
  end

  def fixtures, do: System.fetch_env!("FAKE_SHELF_FIXTURES") |> File.read!() |> JSON.decode!()

  def resolve(file, path) do
    put_fixture("files.resolve:" <> file["id"], %{
      "result" => %{"path" => path, "name" => file["name"], "format" => file["format"]}
    })
  end
end
