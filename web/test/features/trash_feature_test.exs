defmodule ShelfWeb.TrashFeatureTest do
  use Cabbage.Feature, file: "trash.feature", async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import_steps(ShelfWeb.HttpSteps)
  import_steps(ShelfWeb.LiveSteps)

  @endpoint ShelfWebWeb.Endpoint

  setup do
    {:ok, %{view: nil}}
  end
end
