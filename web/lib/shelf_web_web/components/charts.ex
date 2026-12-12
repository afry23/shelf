defmodule ShelfWebWeb.Charts do
  @moduledoc """
  The charts of the dashboard, drawn by the server: one measure each, so one colour and no legend. Every bar is a link
  with its name and number as its accessible name, and the number is written next to it, so nothing depends on colour.

  A bar is `%{name: "PDF", count: 3, to: "/stats?q=format%3Apdf"}`; `label` replaces the accessible name.
  """
  use Phoenix.Component

  alias ShelfWeb.Format

  attr :title, :string, required: true
  attr :bars, :list, required: true
  attr :unit, :any, default: {"work", "works"}
  attr :scroll, :boolean, default: false
  slot :inner_block

  @doc "Horizontal bars: for names, which need room."
  def bar_chart(assigns) do
    assigns = assign(assigns, most: most(assigns.bars))

    ~H"""
    <section class="space-y-2 border-t border-base-300 pt-3">
      <h2 class="text-lg font-semibold">{@title}</h2>
      <ul aria-label={@title} class={["grid gap-0.5 text-sm", @scroll && "max-h-80 overflow-y-auto"]}>
        <li :for={bar <- @bars}>
          <.link
            patch={bar.to}
            aria-label={name(bar, @unit)}
            title={name(bar, @unit)}
            class="grid grid-cols-[minmax(6rem,12rem)_1fr_3rem] items-center gap-3 rounded px-1 py-0.5 hover:bg-base-200"
          >
            <span class="truncate">{bar.name}</span>
            <span class="block h-3" aria-hidden="true">
              <span class="block h-full rounded-r bg-primary" style={"width: #{share(bar, @most)}%"}></span>
            </span>
            <span class="text-right tabular-nums">{bar.count}</span>
          </.link>
        </li>
      </ul>
      {render_slot(@inner_block)}
    </section>
    """
  end

  attr :title, :string, required: true
  attr :bars, :list, required: true
  attr :unit, :any, default: {"work", "works"}
  slot :inner_block

  @doc "Upright columns: for a sequence, such as years."
  def column_chart(assigns) do
    assigns = assign(assigns, most: most(assigns.bars))

    ~H"""
    <section class="space-y-2 border-t border-base-300 pt-3">
      <h2 class="text-lg font-semibold">{@title}</h2>
      <ul aria-label={@title} class="flex items-end gap-0.5 overflow-x-auto pb-1 text-xs">
        <li :for={bar <- @bars} class="min-w-12 max-w-20 flex-1">
          <.link
            patch={bar.to}
            aria-label={name(bar, @unit)}
            title={name(bar, @unit)}
            class="flex flex-col items-center gap-1 rounded py-1 hover:bg-base-200"
          >
            <span class="tabular-nums">{bar.count}</span>
            <span class="flex h-32 w-6 items-end" aria-hidden="true">
              <span class="block w-full rounded-t bg-primary" style={"height: #{share(bar, @most)}%"}></span>
            </span>
            <span class="tabular-nums">{bar.name}</span>
          </.link>
        </li>
      </ul>
      {render_slot(@inner_block)}
    </section>
    """
  end

  defp most(bars), do: Enum.max([1 | Enum.map(bars, & &1.count)])

  # A bar with something in it stays visible next to a much longer one.
  defp share(%{count: count}, most), do: max(Float.round(count / most * 100, 1), 1.0)

  defp name(%{label: label} = bar, {one, many}),
    do: "#{label}: #{Format.plural(bar.count, one, many)}"

  defp name(bar, {one, many}), do: "#{bar.name}: #{Format.plural(bar.count, one, many)}"
end
