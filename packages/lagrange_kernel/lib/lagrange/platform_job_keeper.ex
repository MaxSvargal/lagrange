defmodule Lagrange.Platform.JobKeeper do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  Renews the executing jobs this node's queues run, so the rescuer takes only
  a job whose node stopped (`platform/FR-338`). The renewal is the job's
  `meta.renewed_at`, which `Lagrange.Tenancy.FairEngine.rescue_jobs/3` reads;
  `attempted_at` stays as fetched, since Oban records a finished job only
  while it matches.

  Options: `:oban` (default `Oban`), `:interval_ms` (60 s), `:bound_ms`, how
  long one job is renewed (2 h), and `:name`.
  """
  @moduledoc tier: :internal

  use GenServer

  import Ecto.Query, only: [from: 2]

  require Logger

  @defaults [
    oban: Oban,
    interval_ms: :timer.minutes(1),
    bound_ms: :timer.hours(2),
    name: __MODULE__
  ]

  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    opts = Keyword.merge(@defaults, opts)
    GenServer.start_link(__MODULE__, opts, name: opts[:name])
  end

  @doc "Renews now."
  @spec tick_now(GenServer.server()) :: :ok
  def tick_now(server), do: GenServer.call(server, :tick)

  @impl true
  def init(opts) do
    state = opts |> Map.new() |> Map.put(:seen, %{})
    {:ok, schedule(state)}
  end

  @impl true
  def handle_info(:tick, state), do: {:noreply, state |> renew() |> schedule()}

  @impl true
  def handle_call(:tick, _from, state), do: {:reply, :ok, renew(state)}

  defp schedule(%{interval_ms: interval_ms} = state) do
    Process.send_after(self(), :tick, interval_ms)
    state
  end

  defp renew(%{oban: oban, seen: seen, bound_ms: bound_ms} = state) do
    now = System.monotonic_time(:millisecond)
    seen = for id <- running(oban), into: %{}, do: {id, Map.get(seen, id, now)}
    held = for {id, since} <- seen, now - since < bound_ms, do: id

    if held != [], do: touch(oban, held)
    %{state | seen: seen}
  rescue
    error ->
      Logger.warning("the running jobs could not be renewed: #{Exception.message(error)}")
      state
  catch
    kind, reason ->
      Logger.warning("the running jobs could not be renewed: #{inspect({kind, reason})}")
      state
  end

  defp running(oban), do: oban |> Oban.check_all_queues() |> Enum.flat_map(& &1.running)

  defp touch(oban, ids) do
    at = DateTime.to_iso8601(DateTime.utc_now())

    from(j in Oban.Job,
      where: j.id in ^ids and j.state == "executing",
      update: [
        set: [meta: fragment("jsonb_set(?, '{renewed_at}', to_jsonb(?::text))", j.meta, ^at)]
      ]
    )
    |> then(&Oban.Repo.update_all(Oban.config(oban), &1, []))
  end
end
