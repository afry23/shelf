defmodule ShelfWeb.RpcClientFeatureTest do
  use Cabbage.Feature, file: "rpc-client.feature"
  use ExUnit.Case, async: false

  import ShelfWeb.ShelfFixtures

  alias ShelfWeb.Rpc

  setup do
    dir = tmp_dir("rpc")
    use_fixtures(dir)
    {:ok, %{rpc_result: nil, rpc_results: []}}
  end

  defgiven ~r/^a pool of (?<n>\d+) rpc process(?: with a timeout of (?<ms>\d+) ms)?(?: with the binary "(?<binary>[^"]+)")?$/,
           %{n: n, ms: ms, binary: binary},
           _state do
    opts = [pool_size: String.to_integer(n)]
    opts = if ms == "", do: opts, else: Keyword.put(opts, :timeout_ms, String.to_integer(ms))
    opts = if binary == "", do: opts, else: Keyword.put(opts, :binary, binary)
    start_pool(opts)
    :ok
  end

  defgiven ~r/^a pool of 1 rpc process on a new library made by the real shelf$/, _vars, _state do
    binary = System.fetch_env!("SHELF_BINARY")
    library = Path.join(tmp_dir("real"), "library")
    {_, 0} = System.cmd(binary, ["init", library], stderr_to_stdout: true)
    start_pool(binary: binary, library: library)
    :ok
  end

  defgiven ~r/^shelf answers "(?<method>[^"]+)" with (?<json>\{.*\})$/,
           %{method: method, json: json},
           _state do
    put_fixture(method, %{"result" => JSON.decode!(json)})
    :ok
  end

  defgiven ~r/^shelf answers "(?<method>[^"]+)" with the error "(?<kind>[^"]+)" and the message "(?<message>[^"]+)"$/,
           %{method: method, kind: kind, message: message},
           _state do
    put_fixture(method, %{"error" => %{"kind" => kind, "message" => message}})
    :ok
  end

  defgiven ~r/^shelf answers "(?<method>[^"]+)" with a result of (?<n>\d+) characters$/,
           %{method: method, n: n},
           _state do
    put_fixture(method, %{"big" => String.to_integer(n)})
    :ok
  end

  defgiven ~r/^shelf answers "(?<method>[^"]+)" after (?<ms>\d+) ms$/,
           %{method: method, ms: ms},
           _state do
    put_fixture(method, %{"delay_ms" => String.to_integer(ms), "result" => %{"slow" => true}})
    :ok
  end

  defgiven ~r/^shelf echoes the parameters of "(?<method>[^"]+)"$/, %{method: method}, _state do
    put_fixture(method, %{"echo" => true})
    :ok
  end

  defgiven ~r/^shelf crashes on "(?<method>[^"]+)"$/, %{method: method}, _state do
    put_fixture(method, %{"crash" => true})
    :ok
  end

  defwhen ~r/^I call "(?<method>[^"]+)"(?: with (?<json>\{.*\}))?$/,
          %{method: method, json: json},
          _state do
    params = if json == "", do: %{}, else: JSON.decode!(json)
    {:ok, %{rpc_result: Rpc.call(method, params)}}
  end

  defwhen ~r/^I call "(?<method>[^"]+)" (?<n>\d+) times at once$/,
          %{method: method, n: n},
          _state do
    results =
      1..String.to_integer(n)
      |> Enum.map(fn _ -> Task.async(fn -> Rpc.call(method) end) end)
      |> Task.await_many(20_000)

    {:ok, %{rpc_results: results}}
  end

  defthen ~r/^the call returns ok with "(?<key>[^"]+)" equal to "?(?<value>[^"]*)"?$/,
          %{key: key, value: value},
          %{rpc_result: result} do
    assert {:ok, map} = result
    assert to_string(map[key]) == value
  end

  defthen ~r/^the call returns ok with a result of (?<n>\d+) characters$/, %{n: n}, %{
    rpc_result: result
  } do
    assert {:ok, %{"text" => text}} = result
    assert String.length(text) == String.to_integer(n)
  end

  defthen ~r/^the call returns the error (?<kind>\w+) with the message "(?<message>[^"]+)"$/,
          %{kind: kind, message: message},
          %{rpc_result: result} do
    assert {:error, {atom, text}} = result
    assert Atom.to_string(atom) == kind
    assert text == message
  end

  defthen ~r/^the call returns the error (?<kind>\w+) with a message containing "(?<part>[^"]+)"$/,
          %{kind: kind, part: part},
          %{rpc_result: result} do
    assert {:error, {atom, text}} = result
    assert Atom.to_string(atom) == kind
    assert text =~ part
  end

  defthen ~r/^the call returns the error (?<kind>\w+)$/, %{kind: kind}, %{rpc_result: result} do
    assert {:error, {atom, _}} = result
    assert Atom.to_string(atom) == kind
  end

  defthen ~r/^a later call of "(?<method>[^"]+)" returns ok$/, %{method: method}, _state do
    delete_fixture_if_any("search")
    delete_fixture_if_any("works.patch")
    assert {:ok, _} = Rpc.call(method, %{}, timeout: 15_000)
  end

  defthen ~r/^all (?<n>\d+) calls return ok$/, %{n: n}, %{rpc_results: results} do
    assert length(results) == String.to_integer(n)
    assert Enum.all?(results, &match?({:ok, _}, &1))
  end

  defp delete_fixture_if_any(key), do: delete_fixture(key)
end
