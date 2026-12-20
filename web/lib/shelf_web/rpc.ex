defmodule ShelfWeb.Rpc do
  @moduledoc """
  The client of `shelf rpc`: a pool of processes, each one a `shelf rpc` child, that speak NDJSON.

  `call/3` returns `{:ok, result}` or `{:error, {kind, message}}`. The kinds of an answer from shelf are
  `:not_found`, `:conflict`, `:failed`, `:invalid` and `:index`; the client adds `:timeout` and `:unavailable`.
  """

  alias ShelfWeb.Rpc.{Pool, Worker}

  @type kind :: :not_found | :conflict | :failed | :invalid | :index | :timeout | :unavailable
  @type result :: {:ok, term} | {:error, {kind, String.t()}}

  @doc """
  The child spec of a pool. Options: `:binary`, `:library`, `:pool_size` (default 2), `:timeout_ms`
  (default 30000) and `:name` (default `ShelfWeb.Rpc`).
  """
  def child_spec(opts) do
    name = Keyword.get(opts, :name, __MODULE__)
    pool_opts = Keyword.put(opts, :name, name)

    %{
      id: name,
      start:
        {NimblePool, :start_link,
         [
           [
             worker: {Pool, pool_opts},
             pool_size: Keyword.get(opts, :pool_size, 2),
             lazy: true,
             name: name
           ]
         ]},
      type: :worker
    }
  end

  # The methods that change the library. While an exclusive job (reindex, scan, import) runs, they are refused.
  @writes ~w(works.patch works.setTags works.bulkEdit works.delete works.merge works.link works.unlink
    works.referencesFetch works.enrichApply works.convert works.fetch works.create works.addFile
    readingList.add readingList.remove files.delete files.split files.move
    annotations.add annotations.update annotations.delete reviews.save
    duplicates.keep duplicates.trash duplicates.ignore duplicates.ignoreProbable
    tags.rename tags.merge tags.delete lists.create lists.rename lists.delete lists.add lists.remove lists.move
    savedSearches.save savedSearches.remove review.accept review.dismiss
    organize.apply undo trash.restore)

  @doc "The methods that change the library."
  def writes, do: @writes

  @doc """
  Calls a method. The wait for a free process and the answer share `timeout_ms`. A method that writes gets
  `{:error, {:conflict, "<job> running"}}` while an exclusive job runs.
  """
  @spec call(String.t(), map, keyword) :: result
  def call(method, params \\ %{}, opts \\ []) do
    case method in @writes && ShelfWeb.Jobs.locked() do
      label when is_binary(label) -> {:error, {:conflict, "#{label} running"}}
      _ -> dispatch(method, params, opts)
    end
  end

  defp dispatch(method, params, opts) do
    name =
      Keyword.get_lazy(opts, :name, fn ->
        Application.get_env(:shelf_web, :rpc_name, __MODULE__)
      end)

    timeout = Keyword.get_lazy(opts, :timeout, fn -> Pool.timeout(name) end)

    try do
      NimblePool.checkout!(
        name,
        :rpc,
        fn _from, worker ->
          case Worker.call(worker, method, params, timeout) do
            {:error, {kind, _}} = error when kind in [:timeout, :unavailable] -> {error, :dead}
            other -> {other, :ok}
          end
        end,
        timeout
      )
    catch
      :exit, {:timeout, _} -> {:error, {:timeout, "no free rpc process for #{method}"}}
      :exit, {:noproc, _} -> {:error, {:unavailable, "the rpc pool is not running"}}
    end
  end

  @doc "Like `call/3`, but returns the result or raises."
  @spec call!(String.t(), map, keyword) :: term
  def call!(method, params \\ %{}, opts \\ []) do
    case call(method, params, opts) do
      {:ok, result} -> result
      {:error, {kind, message}} -> raise "rpc #{method} failed (#{kind}): #{message}"
    end
  end
end
