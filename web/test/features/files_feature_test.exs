defmodule ShelfWeb.FilesFeatureTest do
  use Cabbage.Feature, file: "files.feature", async: false

  import ShelfWeb.ShelfFixtures
  import_steps(ShelfWeb.HttpSteps)

  setup do
    {:ok, %{answer: nil, kept_etag: nil, library: nil}}
  end

  defgiven ~r/^a library with the file "(?<id>[^"]+)" of (?<n>\d+) bytes, "(?<name>[^"]+)" of type "(?<type>[^"]+)"$/,
           %{id: id, n: n, name: name, type: type},
           _state do
    dir = tmp_dir("files")
    use_fixtures(dir)
    ShelfWeb.Http.with_library(dir)
    start_pool([])

    path = Path.join(dir, id <> ".bin")
    File.write!(path, content(String.to_integer(n)))
    put_fixture("files.resolve:" <> id, resolved(path, name, type, String.to_integer(n)))
    {:ok, %{library: dir}}
  end

  defgiven ~r/^the file "(?<id>[^"]+)" changed, now (?<n>\d+) bytes$/, %{id: id, n: n}, %{
    library: dir
  } do
    File.write!(Path.join(dir, id <> ".bin"), content(String.to_integer(n)))
    :ok
  end

  defgiven ~r/^shelf does not know the file "(?<id>[^"]+)"$/, %{id: id}, _state do
    put_fixture("files.resolve:" <> id, %{
      "error" => %{"kind" => "NotFound", "message" => "no file #{id}"}
    })

    :ok
  end

  defgiven ~r/^shelf resolves the file "(?<id>[^"]+)" to the path "(?<path>[^"]+)"$/,
           %{id: id, path: path},
           _state do
    put_fixture("files.resolve:" <> id, resolved(path, "x.pdf", "application/pdf", 1))
    :ok
  end

  defgiven ~r/^shelf resolves the file "(?<id>[^"]+)" to the path "(?<path>[^"]+)" in the library$/,
           %{id: id, path: path},
           %{library: dir} do
    put_fixture(
      "files.resolve:" <> id,
      resolved(Path.join(dir, path), "x.pdf", "application/pdf", 1)
    )

    :ok
  end

  defgiven ~r/^a cover for the work "(?<id>[^"]+)" of (?<n>\d+) bytes$/, %{id: id, n: n}, %{
    library: dir
  } do
    path = Path.join(dir, id <> ".jpg")
    File.write!(path, content(String.to_integer(n)))

    put_fixture(
      "files.cover:" <> id,
      resolved(path, id <> ".jpg", "image/jpeg", String.to_integer(n))
    )

    :ok
  end

  defgiven ~r/^shelf has no cover for the work "(?<id>[^"]+)"$/, %{id: id}, _state do
    put_fixture("files.cover:" <> id, %{
      "error" => %{"kind" => "NotFound", "message" => "no cover"}
    })

    :ok
  end

  defgiven ~r/^an article image "(?<name>[^"]+)" of (?<n>\d+) bytes for the file "(?<id>[^"]+)"$/,
           %{name: name, n: n, id: id},
           %{library: dir} do
    path = Path.join(dir, "asset.png")
    File.write!(path, content(String.to_integer(n)))

    put_fixture(
      "files.resolveAsset:#{id}:#{name}",
      resolved(path, name, "image/png", String.to_integer(n))
    )

    :ok
  end

  defthen ~r/^the answer body is the file from byte (?<first>\d+) to byte (?<last>\d+)$/,
          %{first: first, last: last},
          %{answer: answer} do
    first = String.to_integer(first)
    last = String.to_integer(last)
    assert answer.resp_body == binary_part(content(1000), first, last - first + 1)
  end

  # Bytes that tell their place: byte i is rem(i, 251).
  defp content(n), do: for(i <- 0..(n - 1)//1, into: <<>>, do: <<rem(i, 251)>>)

  defp resolved(path, name, type, size) do
    %{
      "result" => %{
        "path" => path,
        "name" => name,
        "format" => Path.extname(name) |> String.trim_leading("."),
        "contentType" => type,
        "size" => size,
        "lastWriteUtc" => "2026-01-01T00:00:00Z"
      }
    }
  end
end
