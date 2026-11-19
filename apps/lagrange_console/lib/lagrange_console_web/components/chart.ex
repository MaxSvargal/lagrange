defmodule LagrangeConsoleWeb.Chart do
  @moduledoc """
  One chart (`monitoring-console/FR-006`): a range of 1 h, 6 h, 1 d, 7 d or
  30 d, the resolution the storage answered for it, and the points pushed
  to the `Chart` hook. `reader` is `fn from, to -> %{resolution:, points:}`;
  a `batch` update reads only the points after the last one shown and
  appends them.
  """
  use Phoenix.LiveComponent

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
     |> push_event("chart-append", %{id: socket.assigns.id, points: encode(fresh)})}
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
      points: encode(points)
    })
  end

  defp seconds(range), do: @ranges |> List.keyfind(range, 0) |> elem(1)

  defp last_at([]), do: nil
  defp last_at(points), do: points |> Enum.map(& &1.at) |> Enum.max(DateTime)

  defp encode(points), do: Enum.map(points, &[DateTime.to_unix(&1.at, :millisecond), &1.value])

  @impl Phoenix.LiveComponent
  def render(assigns) do
    assigns = assign(assigns, ranges: Enum.map(@ranges, &elem(&1, 0)))

    ~H"""
    <section class="chart" id={@id}>
      <header>
        <h3 :if={assigns[:title]}>{@title}</h3>
        <nav class="ranges">
          <button
            :for={range <- @ranges}
            type="button"
            phx-click="range"
            phx-value-range={range}
            phx-target={@myself}
            aria-pressed={to_string(range == @range)}
          >
            {range}
          </button>
        </nav>
        <span class="resolution" data-resolution={@resolution}>{@resolution}</span>
      </header>
      <p :if={@empty?} class="empty">No data in this range.</p>
      <div id={"#{@id}-plot"} class="plot" phx-hook="Chart" phx-update="ignore" data-chart={@id}>
      </div>
    </section>
    """
  end
end
