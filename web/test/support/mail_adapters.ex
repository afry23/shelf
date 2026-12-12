defmodule ShelfWeb.SlowMailAdapter do
  @moduledoc "A mail server that does not answer before the test ends."
  use Swoosh.Adapter

  @impl true
  def deliver(_email, _config) do
    Process.sleep(2_000)
    {:ok, %{}}
  end
end

defmodule ShelfWeb.RefusingMailAdapter do
  @moduledoc "A mail server that does not take the message, with the reason as gen_smtp gives it."
  use Swoosh.Adapter

  @impl true
  def deliver(_email, _config), do: {:error, Application.fetch_env!(:shelf_web, :mail_failure)}
end
