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
end
