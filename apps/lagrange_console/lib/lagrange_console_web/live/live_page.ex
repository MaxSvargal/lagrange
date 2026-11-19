defmodule LagrangeConsoleWeb.LivePage do
  @moduledoc """
  What every page does (design D3): subscribes to its topics once
  connected, reloads its reads a second after a message on them, and
  every 60 s when a message was lost; a source's batch also reaches the page's charts of that source, listed in its `charts` assign as `{source_id, chart_id}`.
  """
  alias Lagrange.Observability.Live

  @refresh_ms 60_000
  @ranges [{"1h", 3600}, {"1d", 86_400}, {"7d", 7 * 86_400}, {"14d", 14 * 86_400}]
  @settle_ms 1_000

  @doc "Subscribes the page to the state kinds `kinds` and, with `sources`, each source's batches."
  @spec watch(Phoenix.LiveView.Socket.t(), [String.t()], [struct()]) ::
          Phoenix.LiveView.Socket.t()
  def watch(socket, kinds, sources \\ []) do
    if Phoenix.LiveView.connected?(socket) do
      Enum.each(kinds, &Live.subscribe(Live.state_topic(&1)))
      Enum.each(sources, &Live.subscribe(Live.source_topic(&1.id)))
      Process.send_after(self(), :refresh, @refresh_ms)
    end

    Phoenix.Component.assign(socket, :reload_due, false)
  end

  @doc "The page's answer to a message: `{:reload, socket}` when it should read again now."
  @spec message(term(), Phoenix.LiveView.Socket.t()) ::
          {:reload | :wait, Phoenix.LiveView.Socket.t()}
  def message(:refresh, socket) do
    Process.send_after(self(), :refresh, @refresh_ms)
    {:reload, socket}
  end

  def message(:reload, socket),
    do: {:reload, Phoenix.Component.assign(socket, :reload_due, false)}

  def message({:batch, source_id, seq} = batch, socket) do
    for {^source_id, id} <- Map.get(socket.assigns, :charts, []),
        do: Phoenix.LiveView.send_update(LagrangeConsoleWeb.Chart, id: id, batch: seq)

    settle(batch, socket)
  end

  def message(topic_message, socket), do: settle(topic_message, socket)

  defp settle(_topic_message, %{assigns: %{reload_due: true}} = socket), do: {:wait, socket}

  defp settle(_topic_message, socket) do
    Process.send_after(self(), :reload, @settle_ms)
    {:wait, Phoenix.Component.assign(socket, :reload_due, true)}
  end

  @doc "The ranges a page offers, as name and seconds."
  @spec ranges() :: [{String.t(), pos_integer()}]
  def ranges, do: @ranges

  @doc "The range `params[\"range\"]` names, else `default`."
  @spec range(map(), String.t()) :: {String.t(), pos_integer()}
  def range(params, default \\ "1d"),
    do: List.keyfind(@ranges, params["range"], 0) || List.keyfind(@ranges, default, 0)
end
