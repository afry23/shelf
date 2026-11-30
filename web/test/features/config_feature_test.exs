defmodule ShelfWeb.ConfigFeatureTest do
  use Cabbage.Feature, file: "config.feature"
  use ExUnit.Case, async: true

  alias ShelfWeb.Config

  setup do
    dir = Path.join(System.tmp_dir!(), "shelf_web_config_#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf!(dir) end)
    {:ok, %{dir: dir, env: %{}, config_file: nil, result: nil}}
  end

  defgiven ~r/^there is no config file$/, _vars, _state do
    {:ok, %{config_file: nil}}
  end

  defgiven ~r/^a config file:$/, %{doc_string: text}, %{dir: dir} do
    file = Path.join(dir, "config.toml")
    File.write!(file, text)
    {:ok, %{config_file: file}}
  end

  defgiven ~r/^the environment variable "(?<name>[^"]+)" is "(?<value>[^"]*)"$/,
           %{name: name, value: value},
           %{env: env} do
    {:ok, %{env: Map.put(env, name, value)}}
  end

  defgiven ~r/^the environment variable "(?<name>[^"]+)" is a text of (?<n>\d+) characters$/,
           %{name: name, n: n},
           %{env: env} do
    {:ok, %{env: Map.put(env, name, String.duplicate("k", String.to_integer(n)))}}
  end

  defgiven ~r/^the environment variable "(?<name>[^"]+)" names a file that does not exist$/,
           %{name: name},
           %{env: env, dir: dir} do
    {:ok, %{env: Map.put(env, name, Path.join(dir, "nowhere.toml")), config_file: nil}}
  end

  defwhen ~r/^the config is loaded$/, _vars, state do
    {:ok, %{result: load(state, false)}}
  end

  defwhen ~r/^the config is loaded for production$/, _vars, state do
    {:ok, %{result: load(state, true)}}
  end

  defthen ~r/^the config value "(?<key>[^"]+)" is "(?<expected>[^"]*)"$/,
          %{key: key, expected: expected},
          %{result: result} do
    assert {:ok, config} = result
    path = key |> String.split(".") |> Enum.map(&String.to_atom/1)
    assert show(get_in(config, path)) == expected
  end

  defthen ~r/^loading fails with a message containing "(?<text>[^"]+)"$/, %{text: text}, %{
    result: result
  } do
    assert {:error, errors} = result

    assert Enum.any?(errors, &String.contains?(&1, text)),
           "no message contains #{inspect(text)}: #{inspect(errors)}"
  end

  defthen ~r/^the config has a secret key base$/, _vars, %{result: result} do
    assert {:ok, config} = result
    assert byte_size(config.server.secret_key_base) >= 64
  end

  defthen ~r/^the endpoint address is the host "(?<host>[^"]+)", the scheme "(?<scheme>[^"]+)" and the port (?<port>\d+)$/,
          %{host: host, scheme: scheme, port: port},
          %{result: {:ok, config}} do
    assert Config.endpoint_url(config.server.public_url) ==
             [host: host, scheme: scheme, port: String.to_integer(port)]
  end

  defthen ~r/^the origin that a socket may come from is "(?<origin>[^"]+)"$/,
          %{origin: origin},
          %{result: {:ok, config}} do
    assert Config.check_origin(config.server.public_url) == [origin]
  end

  defp load(%{env: env, config_file: file, dir: dir}, production?) do
    opts = [
      env: env,
      require_secret: production?,
      default_path: file || Path.join(dir, "default/config.toml")
    ]

    Config.load(opts)
  end

  defp show(nil), do: ""
  defp show(value) when is_binary(value), do: value
  defp show(value) when is_integer(value), do: Integer.to_string(value)
  defp show(value), do: inspect(value, charlists: :as_lists)
end
