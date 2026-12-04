defmodule LagrangeConsoleWeb.Test.ChartLive do
  @moduledoc "A page holding one chart over the test's reader, forwarding batches to it."
  use Phoenix.LiveView

  @impl Phoenix.LiveView
  def mount(_params, %{"test" => test} = session, socket) do
    reader = fn from, to ->
      send(test, {:read, from, to})
      seconds = DateTime.diff(to, from)
      resolution = if seconds <= 21_600, do: :raw, else: :hour
      %{resolution: resolution, points: :persistent_term.get({__MODULE__, test}, [])}
    end

    {:ok,
     assign(socket, reader: reader, scale: session["scale"], range: session["range"] || 3600)}
  end

  @impl Phoenix.LiveView
  def handle_info({:batch, _source, seq}, socket) do
    send_update(LagrangeConsoleWeb.Chart, id: "cpu", batch: seq)
    {:noreply, socket}
  end

  @impl Phoenix.LiveView
  def render(assigns) do
    ~H"""
    <.live_component
      module={LagrangeConsoleWeb.Chart}
      id="cpu"
      title="dev1 CPU"
      range={@range}
      series={[%{name: "cpu", reader: @reader, scale: @scale}]}
    />
    """
  end
end
