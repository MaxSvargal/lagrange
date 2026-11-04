defmodule LagrangeWeb.Shell.Rail.Changes do
  @moduledoc """
  rail changes folded per group into `rail_pending` for
  `@window` ms, then each changed group re-read once through the product's
  `reload:` callback. A change whose group cannot be told (`nil`) is one
  re-read of the whole rail.
  """
  @moduledoc tier: :public
  import Phoenix.Component, only: [assign: 3]

  @window 150

  @typedoc """
  Re-reads one group, or every group for `nil`; the boolean says whether a
  folded change can have moved a run.
  """
  @type reload :: (Phoenix.LiveView.Socket.t(), term(), boolean() ->
                     Phoenix.LiveView.Socket.t())

  @doc "Nothing pending."
  @spec init(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def init(socket), do: assign(socket, :rail_pending, %{})

  @doc "Folds one change; the first of a window schedules `:flush_rail`."
  @spec fold(Phoenix.LiveView.Socket.t(), term(), boolean()) :: Phoenix.LiveView.Socket.t()
  def fold(socket, group_id, moves_run?) do
    pending = socket.assigns.rail_pending
    if pending == %{}, do: LagrangeWeb.Shell.Redraw.schedule(self(), :flush_rail, @window)
    moves_run? = moves_run? or Map.get(pending, group_id, false)
    assign(socket, :rail_pending, Map.put(pending, group_id, moves_run?))
  end

  @doc "Re-reads what the window folded, through `reload:`."
  @spec flush(Phoenix.LiveView.Socket.t(), reload: reload()) :: Phoenix.LiveView.Socket.t()
  def flush(socket, reload: reload) do
    pending = socket.assigns.rail_pending
    socket = assign(socket, :rail_pending, %{})

    if is_map_key(pending, nil) do
      reload.(socket, nil, Enum.any?(Map.values(pending)))
    else
      Enum.reduce(pending, socket, fn {group_id, moves_run?}, socket ->
        reload.(socket, group_id, moves_run?)
      end)
    end
  end
end
