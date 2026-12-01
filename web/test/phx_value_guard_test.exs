defmodule ShelfWeb.PhxValueGuardTest do
  use ExUnit.Case, async: true

  # LiveView overwrites the `value` of the event of a button with the value of the element, which is empty:
  # `phx-value-value` arrives as "" in the browser, although a LiveViewTest click still sends it.
  test "no template names a click parameter `value`" do
    offenders =
      Path.wildcard("lib/**/*.{ex,heex}")
      |> Enum.filter(&(File.read!(&1) =~ "phx-value-value"))

    assert offenders == []
  end
end
