#!/usr/bin/env elixir
# A stand-in for `shelf rpc` in the tests of the web app. It speaks the same NDJSON protocol and answers from a
# fixtures file (env FAKE_SHELF_FIXTURES) that is read again for every request, so a step can change an answer
# while the process runs.
#
# A fixture is looked up under "method:id:name", "method:id" and "method". Its keys:
#   result      the answer (any JSON)
#   error       {"kind": ..., "message": ...}
#   echo        true: answer with the parameters
#   delay_ms    wait before the answer
#   crash       true: end the process without an answer
#   big         n: answer {"text": <n characters>}
# `status` has a default (protocol 1).

defmodule Fake do
  def fixtures do
    with path when is_binary(path) <- System.get_env("FAKE_SHELF_FIXTURES"),
         {:ok, text} <- File.read(path),
         {:ok, map} <- JSON.decode(text) do
      map
    else
      _ -> %{}
    end
  end

  def lookup(fixtures, method, params) do
    id = params["id"]
    name = params["name"]

    [if(id && name, do: "#{method}:#{id}:#{name}"), if(id, do: "#{method}:#{id}"), method]
    |> Enum.reject(&is_nil/1)
    |> Enum.find_value(&Map.get(fixtures, &1))
  end

  def answer(id, %{"crash" => true}, _params), do: {:halt, id}

  def answer(id, %{"delay_ms" => ms} = spec, params) do
    Process.sleep(ms)
    answer(id, Map.delete(spec, "delay_ms"), params)
  end

  def answer(id, %{"error" => error}, _), do: %{"id" => id, "error" => error}
  def answer(id, %{"echo" => true}, params), do: %{"id" => id, "result" => params}

  def answer(id, %{"big" => n}, _),
    do: %{"id" => id, "result" => %{"text" => String.duplicate("a", n)}}

  def answer(id, %{"result" => result}, _), do: %{"id" => id, "result" => result}

  def answer(id, nil, _),
    do: %{"id" => id, "error" => %{"kind" => "NotFound", "message" => "no fixture"}}

  def loop do
    case IO.read(:stdio, :line) do
      :eof ->
        :ok

      {:error, _} ->
        :ok

      line ->
        line = String.trim(line)
        if line == "", do: loop(), else: handle(JSON.decode!(line))
    end
  end

  defp handle(%{"id" => id, "method" => method} = request) do
    params = request["params"] || %{}
    fixtures = fixtures()

    spec =
      case lookup(fixtures, method, params) do
        nil when method == "status" ->
          %{"result" => %{"protocol" => 1, "version" => "fake", "works" => 0, "files" => 0}}

        other ->
          other
      end

    case answer(id, spec, params) do
      {:halt, _} ->
        System.halt(3)

      reply ->
        IO.puts(JSON.encode!(reply))
        loop()
    end
  end
end

Fake.loop()
