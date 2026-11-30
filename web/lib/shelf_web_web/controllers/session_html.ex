defmodule ShelfWebWeb.SessionHTML do
  use ShelfWebWeb, :html

  def new(assigns) do
    ~H"""
    <Layouts.app flash={@flash} live={false}>
      <div class="mx-auto max-w-sm space-y-4">
        <h1 class="text-xl font-semibold">Sign in</h1>
        <p :if={@error} role="alert" class="text-error">{@error}</p>
        <form method="post" action="/login" class="space-y-3">
          <input type="hidden" name="_csrf_token" value={Plug.CSRFProtection.get_csrf_token()} />
          <label class="block">
            <span class="text-sm">Token</span>
            <input
              type="password"
              name="token"
              autocomplete="current-password"
              autofocus
              class="input input-bordered w-full"
            />
          </label>
          <button type="submit" class="btn btn-primary w-full">Sign in</button>
        </form>
      </div>
    </Layouts.app>
    """
  end
end
