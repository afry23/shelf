defmodule ShelfWeb.ShelfFixtures do
  @moduledoc "Helpers for the tests that talk to the fake `shelf rpc` (`test/support/fake_shelf.exs`)."

  @doc "A fresh temp directory, removed when the test ends."
  def tmp_dir(prefix) do
    dir =
      Path.join(System.tmp_dir!(), "shelf_web_#{prefix}_#{System.unique_integer([:positive])}")

    File.mkdir_p!(dir)
    ExUnit.Callbacks.on_exit(fn -> File.rm_rf!(dir) end)
    dir
  end

  def fake_binary, do: Path.expand("test/support/fake_shelf.exs")

  @doc "Points the fake at a fixtures file in `dir` (the child processes inherit the variable)."
  def use_fixtures(dir) do
    path = Path.join(dir, "fixtures.json")
    File.write!(path, "{}")
    System.put_env("FAKE_SHELF_FIXTURES", path)
    ExUnit.Callbacks.on_exit(fn -> System.delete_env("FAKE_SHELF_FIXTURES") end)
    path
  end

  @doc "Adds or replaces one fixture; the fake reads the file again for every request."
  def put_fixture(key, spec) do
    path = System.fetch_env!("FAKE_SHELF_FIXTURES")
    map = path |> File.read!() |> JSON.decode!() |> Map.put(key, spec)
    File.write!(path, JSON.encode!(map))
  end

  def delete_fixture(key) do
    path = System.fetch_env!("FAKE_SHELF_FIXTURES")
    map = path |> File.read!() |> JSON.decode!() |> Map.delete(key)
    File.write!(path, JSON.encode!(map))
  end

  @doc "Starts a pool of the fake under the test's supervisor and makes it the app's pool."
  def start_pool(opts) do
    name = Keyword.get(opts, :name, ShelfWeb.TestRpc)

    opts =
      Keyword.merge(
        [
          binary: fake_binary(),
          library: System.tmp_dir!(),
          pool_size: 1,
          timeout_ms: 10_000,
          name: name
        ],
        opts
      )

    ExUnit.Callbacks.start_supervised!({ShelfWeb.Rpc, opts})
    previous = Application.get_env(:shelf_web, :rpc_name)
    Application.put_env(:shelf_web, :rpc_name, name)

    ExUnit.Callbacks.on_exit(fn ->
      if previous,
        do: Application.put_env(:shelf_web, :rpc_name, previous),
        else: Application.delete_env(:shelf_web, :rpc_name)
    end)

    name
  end

  @doc "The three sample books of the library features."
  def sample_books do
    [
      %{
        "id" => "01J9Z3K0000000000000000001",
        "title" => "Kubernetes Patterns",
        "subtitle" => "Reusable Elements",
        "authors" => ["Bilgin Ibryam"],
        "language" => "en",
        "publisher" => "O'Reilly Media",
        "year" => 2019,
        "tags" => ["cloud/kubernetes", "devops"],
        "readStatus" => "read",
        "formats" => ["epub"],
        "hasCover" => false
      },
      %{
        "id" => "01J9Z3K0000000000000000002",
        "title" => "Event Sourcing in Practice",
        "subtitle" => nil,
        "authors" => ["Jördis Ålander"],
        "language" => "en",
        "publisher" => "Manning Publications",
        "year" => 2021,
        "tags" => ["architektur/ddd", "cloud/azure"],
        "readStatus" => "unread",
        "formats" => ["pdf"],
        "hasCover" => true
      },
      %{
        "id" => "01J9Z3K0000000000000000003",
        "title" => "Verteilte Systeme verstehen",
        "subtitle" => nil,
        "authors" => ["Lukas Weiß"],
        "language" => "de",
        "publisher" => "Manning Publications",
        "year" => 2015,
        "tags" => ["architektur/verteilte-systeme", "architektur/ddd"],
        "readStatus" => "unread",
        "formats" => ["epub"],
        "hasCover" => false
      }
    ]
  end

  def filler_books(n) do
    for i <- 1..n do
      number = i |> Integer.to_string() |> String.pad_leading(3, "0")

      %{
        "id" => "FILLER#{number}",
        "title" => "Filler Book #{number}",
        "subtitle" => nil,
        "authors" => ["Filler Author"],
        "language" => "en",
        "publisher" => "Filler Press",
        "year" => 2000 + rem(i, 20),
        "tags" => [],
        "readStatus" => "unread",
        "formats" => ["epub"],
        "hasCover" => false
      }
    end
  end

  @doc "A fake shelf in a temp dir whose works.browse answers over the given works."
  def start_library(works) do
    use_fixtures(tmp_dir("library"))
    put_fixture("works.browse", %{"dataset" => works})
    start_pool([])
  end
end
