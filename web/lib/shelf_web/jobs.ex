defmodule ShelfWeb.Jobs do
  @moduledoc """
  Long runs of shelf (reindex, scan, import, embeddings, covers, model install) as processes of their own.

  A job starts `shelf <command> --json --progress ndjson --library <library>` as a Port. The progress comes as
  lines `{"phase","done","total"}` on standard error, the result as one JSON object on standard output; both are
  read from one stream, because a line of progress has other keys than the result. Everything else is a message
  (a warning, for instance). The state of every job goes out through `Phoenix.PubSub` on the topic `"jobs"` as
  `{:job, job}`.

  Reindex, scan and import are exclusive: while one of them runs, no other exclusive job starts and the rpc calls
  that write are refused with "<job> running". The other jobs may run next to them, but only one of each kind.
  """

  alias ShelfWeb.Jobs.Manager

  @topic "jobs"

  @kinds %{
    reindex: %{label: "Reindex", args: ["reindex"], exclusive: true},
    reindex_metadata: %{
      label: "Reindex (metadata only)",
      args: ["reindex", "--metadata-only"],
      exclusive: true
    },
    embeddings: %{label: "Embeddings", args: ["reindex", "--embeddings"], exclusive: false},
    scan: %{label: "Scan", args: ["scan"], exclusive: true},
    covers: %{label: "Covers", args: ["covers"], exclusive: false},
    import: %{label: "Import", args: ["import"], exclusive: true},
    model_install: %{label: "Model install", args: ["model", "install"], exclusive: false}
  }

  def kinds, do: Map.keys(@kinds)
  def kind(kind), do: Map.fetch!(@kinds, kind)
  def topic, do: @topic

  def subscribe, do: Phoenix.PubSub.subscribe(ShelfWeb.PubSub, @topic)

  @doc """
  Starts a job. Options: `:path` (import, the file or folder on the server; required), `:move` and `:as`
  (`"paper"`, `"article"` or `"book"`) for import, `:from` (model install: a folder with the model files).
  """
  @spec start(atom, keyword) :: {:ok, String.t()} | {:error, {:conflict | :invalid, String.t()}}
  def start(kind, opts \\ []), do: Manager.start(kind, opts)

  @doc "Asks a running job to stop: SIGTERM, and SIGKILL when it does not end in time."
  def cancel(id), do: Manager.cancel(id)

  @doc "All jobs, newest first: the running ones and the history."
  def list, do: Manager.list()

  def get(id), do: Manager.get(id)

  @doc "The label of a running exclusive job, or nil."
  def locked, do: Manager.locked()

  @doc "Stops the jobs that run and forgets the history (for tests)."
  def reset, do: Manager.reset()

  @doc false
  def args(kind, opts) do
    base = @kinds[kind].args

    case {kind, opts} do
      {:import, opts} ->
        path = opts[:path]

        if is_binary(path) and String.trim(path) != "" do
          flags =
            [if(opts[:move], do: "--move")] ++
              [
                case opts[:as] do
                  "paper" -> "--paper"
                  "article" -> "--article"
                  _ -> nil
                end
              ]

          {:ok, base ++ Enum.reject(flags, &is_nil/1) ++ [String.trim(path)]}
        else
          {:error, {:invalid, "import needs a path on the server"}}
        end

      {:model_install, opts} ->
        case opts[:from] do
          from when is_binary(from) and from != "" -> {:ok, base ++ [from]}
          _ -> {:ok, base}
        end

      _ ->
        {:ok, base}
    end
  end
end
