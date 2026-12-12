defmodule ShelfWeb.Settings do
  @moduledoc "The settings (see `ShelfWeb.Config`) as the running app sees them."

  def all, do: Application.fetch_env!(:shelf_web, :settings)
  def put(settings), do: Application.put_env(:shelf_web, :settings, settings)

  def token, do: all().server.token |> blank_to_nil()
  def kindle, do: all().kindle
  def drive, do: all().drive
  def library, do: all().shelf.library
  def page_size, do: all().ui.page_size
  def page_sizes, do: all().ui.page_sizes

  defp blank_to_nil(""), do: nil
  defp blank_to_nil(value), do: value
end
