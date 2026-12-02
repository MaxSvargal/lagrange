defmodule LagrangeConsoleWeb.Chart do
  @moduledoc """
  Charts (`monitoring-console/FR-006`). The component draws metric series
  over the page's range at the storage's resolution, with the spans a
  `bands:` reader returns shaded (`FR-013`), and reads them again on each
  batch of their source; `panel/1` and `box/1` frame any chart the
  `Chart` hook draws from `data-plot` (design D4).
  """
  use Phoenix.LiveComponent
  use Gettext, backend: LagrangeConsoleWeb.Gettext

  alias LagrangeConsoleWeb.Parts

  attr(:id, :string, required: true)
  attr(:plot, :map, required: true)
  attr(:class, :any, default: "chart")
  attr(:rest, :global)

  def plot(assigns) do
    ~H"""
    <div
      id={@id}
      class={@class}
      phx-hook="Chart"
      phx-update="ignore"
      data-plot={JSON.encode!(Map.put(@plot, :words, words()))}
      {@rest}
    >
    </div>
    """
  end

  attr(:id, :string, required: true)
  attr(:title, :string, required: true)
  attr(:sub, :string, default: nil)
  attr(:tip, :string, default: nil)
  attr(:plot, :map, default: nil)
  attr(:class, :any, default: nil)
  attr(:chart, :any, default: "chart")
  slot(:extra)
  slot(:inner_block)

  def panel(assigns) do
    ~H"""
    <div class={["panel", @class]} id={"#{@id}-panel"}>
      <div class="ph">
        <h2>{@title}</h2>
        <Parts.tip :if={@tip} text={@tip} />
        <span :if={@sub} class="sub">{@sub}</span>
        <div class="spacer"></div>
        {render_slot(@extra)}
        <span data-switch={@id} phx-update="ignore" id={"#{@id}-switch"}></span>
      </div>
      <.plot :if={@plot} id={@id} class={@chart} plot={@plot} />
      {render_slot(@inner_block)}
    </div>
    """
  end

  attr(:id, :string, required: true)
  attr(:title, :string, required: true)
  attr(:sub, :string, default: nil)
  attr(:tip, :string, default: nil)
  attr(:plot, :map, required: true)

  def box(assigns) do
    ~H"""
    <div class="box" id={"#{@id}-box"}>
      <div class="sub2">
        <h3>{@title}</h3>
        <Parts.tip :if={@tip} text={@tip} />
        <span :if={@sub} class="d">{@sub}</span>
        <span class="spacer"></span>
        <span data-switch={@id} phx-update="ignore" id={"#{@id}-switch"}></span>
      </div>
      <.plot id={@id} plot={@plot} />
    </div>
    """
  end

  @doc "The words the chart script draws, in the current language (`monitoring-console/FR-030`)."
  @spec words() :: %{String.t() => String.t()}
  def words do
    %{
      "estimate_axis" => gettext("estimate, k tokens (log)"),
      "actual_axis" => gettext("actual, k tokens (log)"),
      "now" => gettext("now"),
      "empty" => gettext("no data in this range"),
      "view" => gettext("Chart view"),
      "view_line" => gettext("line"),
      "view_area" => gettext("area"),
      "view_step" => gettext("step"),
      "view_bar" => gettext("bar"),
      "view_bars" => gettext("bars"),
      "view_lines" => gettext("lines"),
      "view_bars + lines" => gettext("bars + lines"),
      "view_stacked area" => gettext("stacked area"),
      "view_stacked bar" => gettext("stacked bar"),
      "view_100%" => "100%",
      "view_ring" => gettext("ring"),
      "view_treemap" => gettext("treemap"),
      "view_scatter" => gettext("scatter"),
      "view_heatmap" => gettext("heatmap"),
      "view_calendar" => gettext("calendar"),
      "view_schedule" => gettext("schedule"),
      "view_flow" => gettext("flow"),
      "view_boxplot" => gettext("boxplot"),
      "view_p50 / p95" => "p50 / p95",
      "view_gauge" => gettext("gauge"),
      "view_bullet" => gettext("bullet"),
      "view_work" => gettext("timeline"),
      "unit_GB" => gettext("GB"),
      "unit_MB/s" => gettext("MB/s"),
      "unit_tasks" => gettext("tasks")
    }
  end

  @impl Phoenix.LiveComponent
  def mount(socket), do: {:ok, assign(socket, last_at: nil, resolution: nil, data: [])}

  @impl Phoenix.LiveComponent
  def update(%{batch: _seq}, socket), do: {:ok, load(socket)}

  def update(assigns, socket) do
    fresh? = socket.assigns[:range] != assigns[:range] or socket.assigns.resolution == nil
    socket = assign(socket, assigns)
    {:ok, if(fresh?, do: load(socket), else: socket)}
  end

  defp load(socket) do
    now = DateTime.utc_now()
    from = DateTime.add(now, -socket.assigns.range)

    reads =
      Enum.map(socket.assigns.series, fn s ->
        %{resolution: resolution, points: points} = s.reader.(from, now)
        {s, resolution, points}
      end)

    resolution = Enum.find_value(reads, :raw, fn {_s, r, _p} -> r end)

    data =
      for {s, _r, points} <- reads,
          do:
            %{name: s.name, data: encode(points, s[:scale])}
            |> put_axis(s[:axis])

    assign(socket,
      resolution: resolution,
      last_at: reads |> Enum.flat_map(&elem(&1, 2)) |> last_at(),
      data: data,
      band_spans: spans(socket.assigns[:bands], from, now)
    )
  end

  defp spans(nil, _from, _to), do: []
  defp spans(reader, from, to), do: reader.(from, to)

  defp put_axis(map, nil), do: map
  defp put_axis(map, axis), do: Map.put(map, :axis, axis)

  defp last_at([]), do: nil
  defp last_at(points), do: points |> Enum.map(& &1.at) |> Enum.max(DateTime)

  defp encode(points, scale),
    do: Enum.map(points, &[DateTime.to_unix(&1.at, :millisecond), scaled(&1.value, scale)])

  defp scaled(value, nil), do: value
  defp scaled(value, factor), do: value * factor

  @impl Phoenix.LiveComponent
  def render(assigns) do
    assigns =
      assign(assigns,
        plot: %{
          kind: "gauge",
          views: assigns[:views] || ["line", "area", "step", "bar"],
          series: assigns.data,
          axes: assigns[:axes] || [%{}],
          marks: assigns[:marks] || [],
          bands: assigns[:band_spans] || []
        }
      )

    ~H"""
    <div class={assigns[:class]} data-resolution={@resolution} data-last={@last_at}>
      <%= if assigns[:box] do %>
        <.box id={@id} title={@title} sub={assigns[:sub]} tip={assigns[:tip]} plot={@plot} />
      <% else %>
        <.panel id={@id} title={@title} sub={assigns[:sub]} tip={assigns[:tip]} plot={@plot} />
      <% end %>
    </div>
    """
  end
end
