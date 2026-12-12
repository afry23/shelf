defmodule ShelfWebWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use ShelfWebWeb, :html

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :q, :string, default: "", doc: "the query shown in the search field"

  attr :live, :boolean,
    default: true,
    doc: "false for a page that is no LiveView (no live job badge)"

  attr :wide, :boolean,
    default: false,
    doc: "true for a page that takes the whole width of the window (the reader)"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://phoenix.hexdocs.pm/scopes.html)"

  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <header class="site-header navbar flex-wrap gap-y-2 px-4 sm:px-6 lg:px-8">
      <div class="flex-1">
        <a href="/" class="wordmark">
          <span class="wordmark-spines" aria-hidden="true"><span></span><span></span><span></span></span>
          shelf
        </a>
      </div>
      <nav aria-label="Main" class="-mx-2 flex flex-wrap items-center gap-1 text-sm sm:mx-0">
        <a href="/library" class="nav-link">Library</a>
        <a href="/reading-list" class="nav-link">Reading list</a>
        <a href="/highlights" class="nav-link">Highlights</a>
        <a href="/stats" class="nav-link">Dashboard</a>
        <div class="dropdown dropdown-end">
          <div tabindex="0" role="button" class="nav-link" data-more aria-label="More pages">
            More <.icon name="hero-chevron-down-micro" class="size-4 opacity-60" />
          </div>
          <ul
            tabindex="0"
            class="dropdown-content menu z-10 mt-2 w-44 rounded-box bg-base-200 p-2 shadow"
          >
            <li><a href="/tags">Tags</a></li>
            <li><a href="/review">Review</a></li>
            <li><a href="/duplicates">Duplicates</a></li>
            <li><a href="/organize">Organize</a></li>
            <li><a href="/doctor">Doctor</a></li>
            <li><a href="/trash">Trash</a></li>
            <li><a href="/tools">Tools</a></li>
          </ul>
        </div>
        <.live_component :if={@live} module={ShelfWebWeb.JobsBadge} id="jobs-badge" />
        <a :if={!@live} href="/jobs" class="nav-link">Jobs</a>
      </nav>
      <form action="/search" method="get" role="search" class="flex-1 px-4">
        <input
          type="search"
          name="q"
          value={@q}
          aria-label="Search"
          placeholder="Search the library"
          class="input input-bordered input-sm w-full max-w-md"
        />
      </form>
      <div class="flex-none">
        <ul class="flex px-1 space-x-4 items-center">
          <li><.theme_toggle /></li>
        </ul>
      </div>
    </header>

    <main class="px-4 py-8 sm:px-6 lg:px-8">
      <div class={["mx-auto space-y-4", if(@wide, do: "max-w-none", else: "max-w-6xl")]}>
        {render_slot(@inner_block)}
      </div>
    </main>

    <.flash_group flash={@flash} />
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title="We can't find the internet"
        phx-disconnected={
          show(".phx-client-error #client-error")
          |> JS.remove_attribute("hidden", to: ".phx-client-error #client-error")
        }
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        Attempting to reconnect
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title="Something went wrong!"
        phx-disconnected={
          show(".phx-server-error #server-error")
          |> JS.remove_attribute("hidden", to: ".phx-server-error #server-error")
        }
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        Attempting to reconnect
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end

  @doc """
  Provides dark vs light theme toggle based on themes defined in app.css.

  See <head> in root.html.heex which applies the theme before page load.
  """
  def theme_toggle(assigns) do
    ~H"""
    <div class="card relative flex flex-row items-center border-2 border-base-300 bg-base-300 rounded-full">
      <div class="absolute w-1/3 h-full rounded-full border-1 border-base-200 bg-base-100 brightness-200 left-0 [[data-theme=light]_&]:left-1/3 [[data-theme=dark]_&]:left-2/3 [[data-theme-source=system]_&]:!left-0 transition-[left]" />

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="system"
      >
        <.icon name="hero-computer-desktop-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="light"
      >
        <.icon name="hero-sun-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="dark"
      >
        <.icon name="hero-moon-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>
    </div>
    """
  end
end
