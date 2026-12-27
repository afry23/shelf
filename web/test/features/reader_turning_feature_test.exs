defmodule ShelfWeb.ReaderTurningFeatureTest do
  @moduledoc "Runs the rules of the reader script for turning pages in Node.js."
  use Cabbage.Feature, async: true, file: "reader-turning.feature"

  @module Path.expand("../../assets/js/reader/turning.mjs", __DIR__)
  @modifiers ~w(Shift Ctrl Alt Meta)
  @units %{"pixels" => 0, "lines" => 1, "pages" => 2}

  defgiven ~r/^a book that runs "(?<direction>ltr|rtl)" and is read "(?<flow>paginated|scrolled)"$/,
           %{direction: direction, flow: flow},
           _state do
    {:ok, %{book: %{rtl: direction == "rtl", flow: flow}}}
  end

  defwhen ~r/^I press "(?<keys>[^"]+)" on the "(?<target>text|field|button)"$/,
          %{keys: keys, target: target},
          %{book: book} do
    {modifiers, [key]} = keys |> String.split("+") |> Enum.split(-1)
    assert modifiers -- @modifiers == []

    press =
      Map.merge(book, %{
        key: if(key == "Space", do: " ", else: key),
        modified: modifiers != [],
        target: target
      })

    {:ok, %{turns: run("[rules.keyTurn(input)]", press)}}
  end

  defwhen ~r/^the wheel reports "(?<events>[^"]+)" in "(?<unit>pixels|lines|pages)"(?<ctrl> with Ctrl)?$/,
          %{events: events, unit: unit} = vars,
          %{book: book} do
    ctrl = vars[:ctrl] not in [nil, ""]

    input =
      for event <- String.split(events) do
        [x, y, time] = event |> String.split([",", "@"]) |> Enum.map(&String.to_integer/1)

        Map.merge(book, %{
          deltaX: x,
          deltaY: y,
          deltaMode: @units[unit],
          ctrlKey: ctrl,
          time: time
        })
      end

    {:ok, %{turns: run("input.map(rules.createWheelTurns())", input)}}
  end

  defthen ~r/^the page turn is "(?<turn>[^"]+)"$/, %{turn: turn}, %{turns: turns} do
    assert turns == [if(turn == "none", do: nil, else: turn)]
    :ok
  end

  defthen ~r/^the page turns are "(?<expected>[^"]+)"$/, %{expected: expected}, %{turns: turns} do
    assert Enum.reject(turns, &is_nil/1) == String.split(expected) -- ["none"]
    :ok
  end

  # `expression` sees the module as `rules` and the data as `input`.
  defp run(expression, input) do
    node = System.find_executable("node") || flunk("Node.js is needed to test the reader script")

    script = """
    const [url, json] = process.argv.slice(1)
    const rules = await import(url)
    const input = JSON.parse(json)
    console.log(JSON.stringify(#{expression}))
    """

    args = ["--input-type=module", "-e", script, "--", "file://" <> URI.encode(@module)]
    {output, status} = System.cmd(node, args ++ [JSON.encode!(input)], stderr_to_stdout: true)
    assert status == 0, output
    JSON.decode!(output)
  end
end
