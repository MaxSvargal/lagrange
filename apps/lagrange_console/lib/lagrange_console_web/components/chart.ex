defmodule LagrangeConsoleWeb.Chart do
  @moduledoc """
  One chart (`monitoring-console/FR-006`): a range of 1 h, 6 h, 1 d, 7 d or
  30 d, the resolution the storage answered for it, and the points pushed
  to the `Chart` hook. `reader` is `fn from, to -> %{resolution:, points:}`;
  `unit` (`"%"` or `"GB"`) scales the points it pushes and labels the axis;
  a `batch` update reads only the points after the last one shown and
  appends them. `plot/1` hands the same hook a whole chart as `data-plot`
  (design D4).
  """
  use Phoenix.LiveComponent
  use Gettext, backend: LagrangeConsoleWeb.Gettext

  attr(:id, :string, required: true)
  attr(:plot, :map, required: true, doc: "`%{kind: \"spark\" | \"scatter\" | \"gantt\", ...}`")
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

  @doc "The words the chart script draws, in the current language (`monitoring-console/FR-030`)."
  @spec words() :: %{String.t() => String.t()}
  def words do
    %{
      "estimate_axis" => gettext("estimate, tokens (log)"),
      "actual_axis" => gettext("actual, tokens (log)"),
      "estimate" => gettext("estimate"),
      "actual" => gettext("actual"),
      "projected" => gettext("projected"),
      "critical" => gettext("critical path"),
      "waiting" => gettext("waits on an unfinished change"),
      "now" => gettext("now"),
      "done" => gettext("done"),
      "running" => gettext("running"),
      "approved" => gettext("approved"),
      "draft" => gettext("draft"),
      "unit_GB" => gettext("GB")
    }
  end

  @ranges [{"1h", 3_600}, {"6h", 21_600}, {"1d", 86_400}, {"7d", 604_800}, {"30d", 2_592_000}]

  @impl Phoenix.LiveComponent
  def mount(socket), do: {:ok, assign(socket, range: "1h", last_at: nil, resolution: nil)}

  @impl Phoenix.LiveComponent
  def update(%{batch: _seq}, socket) do
    now = DateTime.utc_now()
    from = socket.assigns.last_at || DateTime.add(now, -seconds(socket.assigns.range))
    %{points: points} = socket.assigns.reader.(from, now)
    fresh = Enum.filter(points, &(DateTime.compare(&1.at, from) == :gt))

    {:ok,
     socket
     |> assign(last_at: last_at(fresh) || socket.assigns.last_at)
     |> push_event("chart-append", %{
       id: socket.assigns.id,
       points: encode(fresh, socket.assigns[:unit])
     })}
  end

  def update(assigns, socket) do
    socket = assign(socket, assigns)
    {:ok, if(socket.assigns.resolution, do: socket, else: load(socket))}
  end

  @impl Phoenix.LiveComponent
  def handle_event("range", %{"range" => range}, socket) do
    if List.keymember?(@ranges, range, 0),
      do: {:noreply, socket |> assign(range: range) |> load()},
      else: {:noreply, socket}
  end

  defp load(socket) do
    now = DateTime.utc_now()

    %{resolution: resolution, points: points} =
      socket.assigns.reader.(DateTime.add(now, -seconds(socket.assigns.range)), now)

    socket
    |> assign(resolution: resolution, last_at: last_at(points), empty?: points == [])
    |> push_event("chart-load", %{
      id: socket.assigns.id,
      title: socket.assigns[:title],
      resolution: resolution,
      unit: socket.assigns[:unit],
      words: words(),
      points: encode(points, socket.assigns[:unit])
    })
  end

  defp resolution(:raw), do: gettext("raw")
  defp resolution(:minute), do: gettext("minute")
  defp resolution(:hour), do: gettext("hour")
  defp resolution(other), do: other

  defp seconds(range), do: @ranges |> List.keyfind(range, 0) |> elem(1)

  defp last_at([]), do: nil
  defp last_at(points), do: points |> Enum.map(& &1.at) |> Enum.max(DateTime)

  defp encode(points, unit),
    do: Enum.map(points, &[DateTime.to_unix(&1.at, :millisecond), scale(&1.value, unit)])

  defp scale(value, "%"), do: value * 100
  defp scale(value, "GB"), do: value / 1.0e9
  defp scale(value, _unit), do: value

  @impl Phoenix.LiveComponent
  def render(assigns) do
    assigns = assign(assigns, ranges: Enum.map(@ranges, &elem(&1, 0)))

    ~H"""
    <section class={["panel chart-panel", assigns[:class]]} id={@id}>
      <div class="ph">
        <h2 :if={assigns[:title]}>{@title}</h2>
        <p :if={assigns[:hint]} class="hint">{@hint}</p>
        <div class="spacer"></div>
        <span class="seg ranges" role="group" aria-label={gettext("Range")}>
          <button
            :for={range <- @ranges}
            type="button"
            phx-click="range"
            phx-value-range={range}
            phx-target={@myself}
            aria-pressed={to_string(range == @range)}
          >
            {LagrangeConsoleWeb.Parts.tick(range)}
          </button>
        </span>
        <span class="res resolution" data-resolution={@resolution}>{resolution(@resolution)}</span>
      </div>
      <p :if={@empty?} class="empty">
        {gettext(
          "No measurements in this period. The server may have been off or not sending data; if it should be running, take a look."
        )}
      </p>
      <div id={"#{@id}-plot"} class="chart" phx-hook="Chart" phx-update="ignore" data-chart={@id}>
      </div>
    </section>
    """
  end
end
