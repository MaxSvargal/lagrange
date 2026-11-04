defmodule Lagrange.Hosting.Routing.CaddyReconciler do
  @moduledoc """
  Writes the platform's route set to the proxy: at boot, on a timer, and
  whenever a caller asks.

  Caddy is the data path; this control-plane process only talks to its
  admin socket. The source is `Lagrange.Hosting.Routing.RouteSource`; the `source:`
  start option exists for tests.

  The failure it exists for is silent on both sides: a proxy restart
  drops every route registered through the admin API while the sandboxes
  stay healthy and the control plane's records stay correct. Nothing is
  in a failed state, and every request reaches the catch-all instead.
  That is why the first run happens immediately at startup rather than
  after the first interval -- a restarted proxy is the case this exists
  for.

  "Could not read the desired routes" is not "the desired set is empty":
  a read error ends the pass with nothing registered, nothing removed,
  and a failure the caller can see.

  A pass writes every route in one `CaddyClient.replace_routes/2`, so no
  hostname kept across a pass is ever unrouted and nothing is diffed. It
  runs as a task under `Lagrange.TaskSupervisor`, so a slow proxy never
  stops this process answering. Callers that ask while a pass runs are
  answered by the pass after it, which reads the source after they
  asked. Publish code asks through `confirm/2`, which never exits.

  The same write withdraws: a hostname with neither a running sandbox nor
  a crawler file is absent from `RouteSource.routes/0`, so its requests
  reach the catch-all and the product's cold-start plug rather than a dead
  port.

  `Lagrange.Hosting.Extension` starts this process only when
  `config :lagrange_hosting, Lagrange.Hosting.Routing.CaddyReconciler, enabled: true`, which
  defaults to `false` because it dials a real proxy admin socket at
  boot. `config/prod.exs` turns it on.

  The product's `config/runtime.exs` can turn it off without a rebuild, and
  unset keeps the default. A new host's first boot sets it to `0` and lets the static
  Caddyfile serve.
  """
  @moduledoc tier: :public
  use GenServer

  require Logger

  alias Lagrange.Hosting.Routing.CaddyClient
  alias Lagrange.Hosting.Workers.RequestActivityScrapeWorker

  @default_interval :timer.minutes(5)

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: Keyword.get(opts, :name, __MODULE__))
  end

  @doc "Reconciles now. Returns the number of routes registered."
  @spec reconcile(GenServer.server()) :: {:ok, non_neg_integer()} | {:error, term()}
  def reconcile(server \\ __MODULE__), do: GenServer.call(server, :reconcile, 30_000)

  @doc """
  Asks for a pass and waits at most `timeout` for it to confirm. Never
  exits.

  The only way publish code asks the router for anything. `:ok` is a
  pass that ran after the request; `{:unconfirmed, reason}` is one that
  failed or did not answer in time; `:no_router` is a host that runs no
  reconciler at all, which a staging publish on a developer's machine
  is.

  Catching the timeout exit here is deliberate, not a swallowed fault:
  the request stays queued in the reconciler and the pass it triggers
  still runs; only the publish stops waiting for it.
  """
  @spec confirm(GenServer.server(), timeout()) :: :ok | {:unconfirmed, term()} | :no_router
  def confirm(server \\ __MODULE__, timeout \\ 5_000) do
    if GenServer.whereis(server) do
      case GenServer.call(server, :reconcile, timeout) do
        {:ok, _count} -> :ok
        {:error, reason} -> {:unconfirmed, reason}
      end
    else
      :no_router
    end
  catch
    :exit, {:timeout, _call} -> {:unconfirmed, :timeout}
    :exit, {:noproc, _call} -> :no_router
    :exit, reason -> {:unconfirmed, reason}
  end

  @doc """
  Asks for a pass and returns at once, for a caller that needs no
  confirmation. The pass runs, or joins the one after the running pass.
  With no `server`, it asks the one configured as `:server`, else this
  module's name.
  """
  @spec request(GenServer.server()) :: :ok
  def request(server), do: GenServer.cast(server, :reconcile)

  @spec request() :: :ok
  def request, do: request(configured_server())

  defp configured_server,
    do:
      Keyword.get(Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, []), :server, __MODULE__)

  @typedoc "The last finished pass (`routing/FR-061`); `nil` before the first."
  @type status :: %{
          last: nil | %{result: {:ok, non_neg_integer()} | {:error, term()}, at: DateTime.t()},
          failing_since: DateTime.t() | nil
        }

  @doc """
  The last finished pass and since when passes have been failing, without
  waiting for a pass. `:no_router` where no reconciler runs.
  """
  @spec status() :: status() | :no_router
  def status, do: status(configured_server())

  @doc false
  @spec status(GenServer.server()) :: status() | :no_router
  def status(server) do
    GenServer.call(server, :status)
  catch
    :exit, _reason -> :no_router
  end

  @impl true
  def init(opts) do
    state = %{
      # ⚠️ `Keyword.get/3`, not `||`. With `||` an explicit `source: nil` falls
      # back to the default, so there would be no way to say "no source" -- and
      # a caller that passes nil means it.
      source: Keyword.get(opts, :source, Lagrange.Hosting.Routing.RouteSource),
      interval: Keyword.get(opts, :interval, configured_interval()),
      client_opts: Keyword.get(opts, :client_opts, []),
      # The pass in flight, as `%{ref: task_ref, callers: [from]}`, or nil.
      running: nil,
      # Callers that asked while a pass ran; the next pass answers them.
      waiting: [],
      # Whether anything asked while a pass ran, callers or not.
      dirty: false,
      last: nil,
      failing_since: nil
    }

    # `{:continue, ...}` rather than a timer: the first pass starts before this
    # process handles anything else, which is what "immediately at startup"
    # has to mean for it to be worth having.
    {:ok, state, {:continue, :reconcile}}
  end

  @impl true
  def handle_continue(:reconcile, state), do: {:noreply, state |> requested(nil) |> schedule()}

  @impl true
  def handle_call(:reconcile, from, state), do: {:noreply, requested(state, from)}

  def handle_call(:status, _from, state),
    do: {:reply, Map.take(state, [:last, :failing_since]), state}

  @impl true
  def handle_cast(:reconcile, state), do: {:noreply, requested(state, nil)}

  @impl true
  def handle_info(:reconcile, state), do: {:noreply, state |> requested(nil) |> schedule()}

  def handle_info({ref, result}, %{running: %{ref: ref}} = state) do
    Process.demonitor(ref, [:flush])
    {:noreply, finished(state, result)}
  end

  def handle_info({:DOWN, ref, :process, _pid, reason}, %{running: %{ref: ref}} = state) do
    Logger.error("caddy reconciler: a pass crashed: #{inspect(reason)}")
    {:noreply, finished(state, {:error, {:pass_crashed, reason}})}
  end

  def handle_info(_stale, state), do: {:noreply, state}

  # The pass runs in a task, never in this loop: a pass in the loop would
  # block the timer, every other caller and the caller itself for as
  # long as the proxy took to answer, stranding publishes.
  #
  # A request while a pass runs does not start a second one: it marks the
  # state dirty and, for a call, waits. The running pass read the source
  # before the request arrived, so it cannot answer it; the one that follows
  # reads it after, and answers everyone who waited, however many they are.
  defp requested(%{running: nil} = state, from), do: started(state, callers(from))

  defp requested(state, from),
    do: %{state | waiting: state.waiting ++ callers(from), dirty: true}

  defp callers(nil), do: []
  defp callers(from), do: [from]

  defp started(state, callers) do
    pass = Map.take(state, [:source, :client_opts])
    task = Task.Supervisor.async_nolink(Lagrange.TaskSupervisor, fn -> run(pass) end)
    %{state | running: %{ref: task.ref, callers: callers}, waiting: [], dirty: false}
  end

  defp finished(%{running: %{callers: callers}} = state, result) do
    Enum.each(callers, &GenServer.reply(&1, result))
    state = %{record(state, result) | running: nil}

    if state.dirty, do: started(state, state.waiting), else: state
  end

  defp record(state, result) do
    at = DateTime.utc_now()

    failing_since =
      case result do
        {:ok, _count} -> nil
        _failed -> state.failing_since || at
      end

    %{state | last: %{result: result, at: at}, failing_since: failing_since}
  end

  defp schedule(%{interval: interval} = state) do
    Process.send_after(self(), :reconcile, interval)
    state
  end

  # Read from configuration because `Lagrange.Hosting.Extension.children/1` starts
  # this process with no options. Development wants a short interval; absence
  # means `@default_interval`, five minutes.
  defp configured_interval do
    :lagrange_hosting
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get(:interval, @default_interval)
  end

  # No source means there is nothing to reconcile from, which is what an
  # explicit `source: nil` asks for -- a test that starts this process without
  # wanting it to read the platform's database. Logged once per run rather than
  # silently skipped: a misconfigured source and an intentionally absent one
  # look identical otherwise.
  defp run(%{source: nil}) do
    Logger.debug("caddy reconciler: no route source configured; nothing to reconcile")
    {:ok, 0}
  end

  # A named source whose module is not loaded must neither crash nor read
  # as an empty route set. The `source:` start option can name one that
  # is missing. An error rather than `{:ok, 0}`: a named source means
  # routes are expected, and success with none written would claim a
  # convergence that never read the source.
  defp run(%{source: source} = state) when is_atom(source) do
    if Code.ensure_loaded?(source) and function_exported?(source, :routes, 0) do
      reconcile_from(state)
    else
      Logger.error(
        "caddy reconciler: route source #{inspect(source)} is not available; " <>
          "nothing will be reconciled"
      )

      {:error, {:route_source_unavailable, source}}
    end
  end

  defp reconcile_from(%{source: source} = state) do
    case read_routes(source) do
      {:ok, routes} ->
        register(routes, state)

      {:error, reason} ->
        # Nothing is registered and nothing is removed. The pass fails, and the
        # edge keeps whatever it already had.
        Logger.error(
          "caddy reconciler: route source #{inspect(source)} could not be read; " <>
            "leaving the edge as it is. #{inspect(reason)}"
        )

        {:error, reason}
    end
  end

  # A source that answers by querying the control plane's database can fail the
  # way any read fails, and it reaches here as a raise or an exit rather than as
  # a value -- `RouteSource.routes/0` returns a list by contract.
  defp read_routes(source) do
    {:ok, source.routes()}
  rescue
    error -> {:error, {:route_source_failed, source, Exception.message(error)}}
  catch
    :exit, reason -> {:error, {:route_source_failed, source, reason}}
  end

  defp register(routes, %{client_opts: client_opts}) do
    # All or nothing: the set is one write, so a failed pass registers
    # none of it and the edge keeps what it had. Reported, not
    # swallowed -- every hostname that should have moved and did not is
    # attributable to the proxy.
    {result, registered, failed} =
      case CaddyClient.replace_routes(routes, write_opts(client_opts)) do
        {:ok, count} ->
          {{:ok, count}, count, 0}

        {:error, reason} = error ->
          Logger.error(
            "caddy reconciler: the route set (#{length(routes)} route(s)) was not written: " <>
              inspect(reason)
          )

          {error, 0, length(routes)}
      end

    :telemetry.execute(
      [:lagrange, :routing, :caddy, :reconciled],
      %{registered: registered, failed: failed},
      %{}
    )

    result
  end

  defp write_opts(client_opts) do
    if enabled?(),
      do: Keyword.put_new(client_opts, :before_write, &pass_before_reload/0),
      else: client_opts
  end

  defp enabled? do
    Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])[:enabled] == true
  end

  # Routing never waits on activity: a pass that fails costs the sweep one
  # interval, and the write goes on.
  defp pass_before_reload do
    case guarded(&RequestActivityScrapeWorker.pass_before_reload/0) do
      mark when is_function(mark, 0) -> fn -> guarded(mark) end
      nil -> nil
    end
  end

  defp guarded(fun) do
    fun.()
  rescue
    error ->
      Logger.warning("caddy reconciler: pass before reload failed: #{inspect(error)}")
      nil
  catch
    kind, reason ->
      Logger.warning("caddy reconciler: pass before reload failed: #{inspect({kind, reason})}")
      nil
  end
end
