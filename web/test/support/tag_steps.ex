defmodule ShelfWeb.TagSteps do
  @moduledoc "What shelf answers when a tag is changed; the features of the tags page and of the tag tree share it."
  use Cabbage.Feature

  defgiven ~r/^shelf renames "(?<from>[^"]+)" to "(?<to>[^"]+)" on (?<n>\d+) works$/,
           %{from: from, to: to, n: n},
           _state do
    ShelfWeb.ShelfFixtures.put_fixture("tags.rename", %{
      "cases" => [
        %{
          "when" => %{"from" => from, "to" => to},
          "result" => %{"from" => from, "to" => to, "changed" => String.to_integer(n)}
        }
      ]
    })

    :ok
  end

  defgiven ~r/^shelf merges "(?<from>[^"]+)" into "(?<into>[^"]+)" on (?<n>\d+) works$/,
           %{from: from, into: into, n: n},
           _state do
    ShelfWeb.ShelfFixtures.put_fixture("tags.merge", %{
      "cases" => [
        %{
          "when" => %{"from" => from, "into" => into},
          "result" => %{"from" => from, "to" => into, "changed" => String.to_integer(n)}
        }
      ]
    })

    :ok
  end

  defgiven ~r/^shelf deletes "(?<tag>[^"]+)" on (?<n>\d+) works$/, %{tag: tag, n: n}, _state do
    ShelfWeb.ShelfFixtures.put_fixture("tags.delete", %{
      "cases" => [
        %{
          "when" => %{"tag" => tag},
          "result" => %{"tag" => tag, "changed" => String.to_integer(n)}
        }
      ]
    })

    :ok
  end
end
