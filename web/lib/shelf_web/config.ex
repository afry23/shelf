defmodule ShelfWeb.Config do
  @moduledoc """
  The settings of the web app, read from a `config.toml`.

  The file is `$SHELF_WEB_CONFIG` (it must exist then) or `/config/shelf-web/config.toml` (it may be missing).
  Environment variables win over the file. Every wrong value is reported with its key, all in one message.
  """

  @default_path "/config/shelf-web/config.toml"

  @defaults %{
    server: %{port: 4000, bind: "127.0.0.1", token: nil, secret_key_base: nil, public_url: nil},
    shelf: %{binary: "/app/shelf", library: "/library"},
    rpc: %{pool_size: 2, timeout_ms: 30_000},
    ui: %{page_size: 20, page_sizes: [20, 40, 60, 80, 100]},
    jobs: %{history: 50}
  }

  # {section, key, environment variables in order of precedence, type}
  @env [
    {:server, :port, ["SHELF_WEB_PORT", "PORT"], :port},
    {:server, :bind, ["SHELF_WEB_BIND"], :string},
    {:server, :token, ["SHELF_WEB_TOKEN"], :string},
    {:server, :secret_key_base, ["SECRET_KEY_BASE"], :string},
    {:server, :public_url, ["SHELF_WEB_PUBLIC_URL"], :string},
    {:shelf, :binary, ["SHELF_BINARY"], :string},
    {:shelf, :library, ["SHELF_LIBRARY"], :string},
    {:rpc, :pool_size, ["SHELF_WEB_POOL_SIZE"], :pos_int},
    {:rpc, :timeout_ms, ["SHELF_WEB_RPC_TIMEOUT_MS"], :pos_int},
    {:ui, :page_size, ["SHELF_WEB_PAGE_SIZE"], :pos_int},
    {:jobs, :history, ["SHELF_WEB_JOBS_HISTORY"], :pos_int}
  ]

  @type t :: %{required(atom) => %{required(atom) => term}}

  @doc """
  Reads the settings.

  Options: `:env` (a map of variables, default the real environment), `:path` (a file that must exist),
  `:default_path` (used when no `$SHELF_WEB_CONFIG` is set; may be missing), `:require_secret` (a production start).
  """
  @spec load(keyword) :: {:ok, t} | {:error, [String.t()]}
  def load(opts \\ []) do
    env = Keyword.get_lazy(opts, :env, &System.get_env/0)

    with {:ok, file} <- read_file(opts, env) do
      {config, errors} =
        Enum.reduce(@env, {@defaults, []}, fn {section, key, vars, type}, {acc, errs} ->
          raw =
            from_env(env, vars)
            |> fallback(get_in(file, [Access.key(to_string(section), %{}), to_string(key)]))

          case raw do
            :none ->
              {acc, errs}

            {:env, text} ->
              case cast_env(type, text) do
                {:ok, value} -> {put_in(acc, [section, key], value), errs}
                :error -> {acc, [message(section, key, type) | errs]}
              end

            {:file, value} ->
              {put_in(acc, [section, key], value), errs}
          end
        end)

      config = put_in(config, [:ui, :page_sizes], page_sizes(file, config))
      errors = errors ++ validate(config, opts)
      if errors == [], do: {:ok, config}, else: {:error, Enum.reverse(errors)}
    end
  end

  @doc "Like `load/1`, but raises with every problem in the message."
  @spec load!(keyword) :: t
  def load!(opts \\ []) do
    case load(opts) do
      {:ok, config} ->
        config

      {:error, errors} ->
        raise ArgumentError, "invalid web app config:\n  " <> Enum.join(errors, "\n  ")
    end
  end

  @doc "True for an address on the loopback interface only."
  @spec loopback?(String.t()) :: boolean
  def loopback?("localhost"), do: true

  def loopback?(bind) do
    case :inet.parse_address(String.to_charlist(bind)) do
      {:ok, {127, _, _, _}} -> true
      {:ok, {0, 0, 0, 0, 0, 0, 0, 1}} -> true
      _ -> false
    end
  end

  @doc """
  The address of the endpoint for a public URL (`https://shelf.home.example`): the app sits behind a proxy that
  terminates TLS and passes the host name, so the app must not take its own address for the one of the site.
  """
  @spec endpoint_url(String.t()) :: keyword
  def endpoint_url(public_url) do
    uri = URI.parse(public_url)
    [host: uri.host, scheme: uri.scheme, port: uri.port]
  end

  @doc "The origin that a socket may come from for a public URL: the site, with its scheme and a port that is not the usual one."
  @spec check_origin(String.t()) :: [String.t()]
  def check_origin(public_url) do
    uri = URI.parse(public_url)
    port = if uri.port == URI.default_port(uri.scheme), do: "", else: ":#{uri.port}"
    ["#{uri.scheme}://#{uri.host}#{port}"]
  end

  @doc "The address as a tuple, for the endpoint."
  @spec bind_ip(String.t()) :: :inet.ip_address()
  def bind_ip("localhost"), do: {127, 0, 0, 1}

  def bind_ip(bind) do
    {:ok, ip} = :inet.parse_address(String.to_charlist(bind))
    ip
  end

  # -- the file

  defp read_file(opts, env) do
    {path, required?} =
      cond do
        opts[:path] -> {opts[:path], true}
        env["SHELF_WEB_CONFIG"] not in [nil, ""] -> {env["SHELF_WEB_CONFIG"], true}
        true -> {Keyword.get(opts, :default_path, @default_path), false}
      end

    cond do
      File.regular?(path) ->
        case Toml.decode_file(path) do
          {:ok, map} -> {:ok, map}
          {:error, reason} -> {:error, ["cannot read #{path}: #{describe(reason)}"]}
        end

      required? ->
        {:error, ["config file #{path} does not exist"]}

      true ->
        {:ok, %{}}
    end
  end

  defp describe({:invalid_toml, reason}), do: to_string(reason)
  defp describe(reason) when is_binary(reason), do: reason
  defp describe(reason), do: inspect(reason)

  # -- the sources

  defp from_env(env, vars) do
    Enum.find_value(vars, :none, fn var ->
      case env[var] do
        nil -> nil
        "" -> nil
        text -> {:env, text}
      end
    end)
  end

  defp fallback(:none, nil), do: :none
  defp fallback(:none, value), do: {:file, value}
  defp fallback(found, _), do: found

  defp cast_env(:string, text), do: {:ok, text}
  defp cast_env(:port, text), do: cast_int(text)
  defp cast_env(:pos_int, text), do: cast_int(text)

  defp cast_int(text) do
    case Integer.parse(text) do
      {int, ""} -> {:ok, int}
      _ -> :error
    end
  end

  defp page_sizes(file, config) do
    case get_in(file, ["ui", "page_sizes"]) do
      nil -> config.ui.page_sizes
      list -> list
    end
  end

  # -- the checks

  defp validate(config, opts) do
    []
    |> check(positive_int?(config.rpc.pool_size), "rpc.pool_size must be a positive integer")
    |> check(positive_int?(config.rpc.timeout_ms), "rpc.timeout_ms must be a positive integer")
    |> check(positive_int?(config.jobs.history), "jobs.history must be a positive integer")
    |> check(port?(config.server.port), "server.port must be between 1 and 65535")
    |> check(is_binary(config.shelf.binary), "shelf.binary must be a text")
    |> check(is_binary(config.shelf.library), "shelf.library must be a text")
    |> validate_page_sizes(config)
    |> validate_bind(config)
    |> validate_public_url(config)
    |> validate_secret(config, opts)
  end

  defp validate_page_sizes(errors, %{ui: %{page_size: size, page_sizes: sizes}}) do
    cond do
      not (is_list(sizes) and sizes != [] and Enum.all?(sizes, &positive_int?/1)) ->
        ["ui.page_sizes must be a list of positive integers" | errors]

      not positive_int?(size) ->
        ["ui.page_size must be a positive integer" | errors]

      size not in sizes ->
        ["ui.page_size must be one of #{inspect(sizes)}, got #{size}" | errors]

      true ->
        errors
    end
  end

  defp validate_bind(errors, %{server: %{bind: bind, token: token}}) do
    cond do
      not is_binary(bind) or
          (bind != "localhost" and
             not match?({:ok, _}, :inet.parse_address(String.to_charlist(bind)))) ->
        ["server.bind must be an IP address or localhost" | errors]

      not loopback?(bind) and token in [nil, ""] ->
        ["server.token is required when server.bind is not a loopback address (#{bind})" | errors]

      true ->
        errors
    end
  end

  defp validate_public_url(errors, %{server: %{public_url: nil}}), do: errors

  defp validate_public_url(errors, %{server: %{public_url: url}}) do
    uri = is_binary(url) && URI.parse(url)

    if (uri && uri.scheme in ["http", "https"]) and uri.host not in [nil, ""] and
         uri.path in [nil, "", "/"] and uri.query == nil and uri.fragment == nil do
      errors
    else
      [
        "server.public_url must be the address of the site, like https://shelf.example.org"
        | errors
      ]
    end
  end

  defp validate_secret(errors, %{server: %{secret_key_base: secret}}, opts) do
    cond do
      not Keyword.get(opts, :require_secret, false) ->
        errors

      secret in [nil, ""] ->
        [
          "server.secret_key_base is required (or SECRET_KEY_BASE); make one with `mix phx.gen.secret`"
          | errors
        ]

      byte_size(secret) < 64 ->
        ["server.secret_key_base must have at least 64 characters" | errors]

      true ->
        errors
    end
  end

  defp check(errors, true, _message), do: errors
  defp check(errors, false, message), do: [message | errors]

  defp positive_int?(value), do: is_integer(value) and value > 0
  defp port?(value), do: is_integer(value) and value in 1..65_535

  defp message(:server, :port, _), do: "server.port must be between 1 and 65535"
  defp message(section, key, :pos_int), do: "#{section}.#{key} must be a positive integer"
  defp message(section, key, _), do: "#{section}.#{key} is not valid"
end
