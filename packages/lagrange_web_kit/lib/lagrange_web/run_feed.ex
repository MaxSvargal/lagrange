defmodule LagrangeWeb.RunFeed do
  @moduledoc """
  How a LiveView follows a run: `use` it, call `follow/2`,
  and read `@feed` (`Lagrange.Engine.Feed`) and the `:feed_stages` stream. Live
  events are folded in a `:handle_info` hook with no database read, then
  handed to the view's `c:handle_feed/2`.
  """
  @moduledoc tier: :extension

  import Phoenix.Component, only: [assign: 3]

  require Logger

  alias Lagrange.Engine.Events
  alias Lagrange.Engine.Feed
  alias Lagrange.Engine.Port.AgentRuns
  alias Lagrange.Engine.Port.EventView
  alias Lagrange.Engine.Port.RunView
  alias Phoenix.LiveView
  alias Phoenix.LiveView.Socket

  @callback handle_feed(delivered :: [EventView.t()], Socket.t()) :: Socket.t()

  defmacro __using__(_opts) do
    quote do
      @behaviour LagrangeWeb.RunFeed
      on_mount LagrangeWeb.RunFeed

      def handle_feed(_delivered, socket), do: socket

      defoverridable handle_feed: 2
    end
  end

  @doc false
  def on_mount(:default, _params, _session, socket) do
    {:cont,
     socket
     |> assign(:feed, nil)
     |> assign(:run_feed_subscription, nil)
     |> LiveView.attach_hook(:run_feed, :handle_info, &hook/2)}
  end

  defp hook(message, socket) do
    case socket.assigns[:run_feed_subscription] do
      nil -> {:cont, socket}
      subscription -> offered(socket, subscription, message)
    end
  end

  defp offered(socket, subscription, message) do
    case AgentRuns.absorb(subscription, message) do
      {:ok, subscription, delivered} ->
        socket = assign(socket, :run_feed_subscription, subscription)
        {:halt, deliver(socket, delivered)}

      :ignore ->
        {:cont, socket}
    end
  end

  @doc """
  Follows `run`: its history is read once, and its events then arrive live.
  Following the run already followed resumes from the feed's cursor and
  hands only the missed events to `c:handle_feed/2`.
  """
  @spec follow(Socket.t(), RunView.t()) :: Socket.t()
  def follow(socket, %RunView{} = run), do: socket |> follow(run, []) |> elem(0)

  @doc """
  `follow/2` taking `history:`, events of `run` the caller already read in
  `seq` order, and answering the events read past them as well. Those events
  reach `c:handle_feed/2` once, as live ones do (`web-shell/FR-412`); the
  history does not.
  """
  @spec follow(Socket.t(), RunView.t(), keyword()) :: {Socket.t(), [EventView.t()]}
  def follow(socket, %RunView{id: run_id} = run, opts) do
    case socket.assigns[:feed] do
      %Feed{run: %{id: ^run_id}} = feed when not is_nil(socket.assigns.run_feed_subscription) ->
        refollow(socket, run, feed)

      _other ->
        start(unfollow(socket), run, Keyword.get(opts, :history, []))
    end
  end

  defp refollow(socket, run, feed) do
    socket = close(socket)

    case AgentRuns.subscribe(run.id, scope: socket.assigns.scope, after_seq: Feed.cursor(feed)) do
      {:ok, subscription, missed} ->
        socket = assign(socket, :run_feed_subscription, subscription)
        {deliver(socket, missed), missed}

      {:error, _reason} ->
        {socket, []}
    end
  end

  defp start(socket, run, history) do
    feed = Feed.replay(run, history)

    case AgentRuns.subscribe(run.id, scope: socket.assigns.scope, after_seq: Feed.cursor(feed)) do
      {:ok, subscription, read} ->
        socket =
          socket
          |> assign(:run_feed_subscription, subscription)
          |> assign(:feed, feed)
          |> LiveView.stream(:feed_stages, feed.stages, reset: true)

        {deliver(socket, read), read}

      {:error, _reason} ->
        {assign(socket, :feed, feed), []}
    end
  end

  @doc """
  Joins a resource's notification `topic` and holds it under `key`, leaving
  the topic held there before; a nil `topic` leaves it. The view folds what
  arrives with `Lagrange.Resource.Feed.absorb/2` (`platform/FR-020`).
  """
  @spec follow_topic(Socket.t(), atom(), String.t() | nil) :: Socket.t()
  def follow_topic(socket, key, topic) do
    case socket.assigns[key] do
      ^topic ->
        socket

      held ->
        if LiveView.connected?(socket) do
          if held, do: Events.unsubscribe(held)
          assign(socket, key, if(topic, do: joined(socket, topic)))
        else
          assign(socket, key, topic)
        end
    end
  end

  defp joined(socket, topic) do
    with %Lagrange.Scope{} = scope <- socket.assigns[:scope],
         :ok <- Events.join(Lagrange.Scope.tenant_id(scope), topic) do
      topic
    else
      refused ->
        Logger.warning("run feed: topic #{topic} was not joined: #{inspect(refused)}")
        nil
    end
  end

  @doc "Stops following the run; `@feed` goes with it."
  @spec unfollow(Socket.t()) :: Socket.t()
  def unfollow(socket), do: socket |> close() |> assign(:feed, nil)

  defp close(socket) do
    case socket.assigns[:run_feed_subscription] do
      nil ->
        socket

      subscription ->
        :ok = AgentRuns.unsubscribe(subscription)
        assign(socket, :run_feed_subscription, nil)
    end
  end

  defp deliver(socket, []), do: socket

  defp deliver(socket, delivered) do
    view = socket.view
    before = socket.assigns.feed
    feed = Enum.reduce(delivered, before, &Feed.absorb(&2, &1))

    socket = socket |> assign(:feed, feed) |> insert_changed(before.stages, feed.stages)
    view.handle_feed(delivered, socket)
  end

  defp insert_changed(socket, same, same), do: socket

  defp insert_changed(socket, before, stages) do
    held = MapSet.new(before)

    Enum.reduce(stages, socket, fn stage, socket ->
      if MapSet.member?(held, stage),
        do: socket,
        else: LiveView.stream_insert(socket, :feed_stages, stage)
    end)
  end
end
