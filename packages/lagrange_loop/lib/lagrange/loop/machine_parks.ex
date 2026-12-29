defmodule Lagrange.Loop.MachineParks do
  @moduledoc """
  The changes held only by runs the machine parked (`coding-loop/FR-795`):
  each waiting run of the change has the kind `harness`, `base_moved` or
  `stale_approval` (`coding-loop/FR-792`) or one of
  `Lagrange.Loop.MachineCheck` (`coding-loop/FR-2061`). `heads/4` reads one head per such
  change: `:moved` once the base moved past the commit each park recorded
  and the steward retries nothing, or once the park's backoff passed
  (`coding-loop/FR-10465`) or its check passes on this host
  (`coding-loop/FR-2062`), `:kept` until then, and `:spent` after the
  `machine_retries` of one of its tasks. A change that also holds a run
  parked otherwise reads `:agent` and waits on that run's ask. `retry/2`
  withdraws the runs of a moved head, for the watch to start the change
  again; `spent/2` keeps one orchestrator item per cause of the spent heads.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Decide, Delivery, Git, HostProfile, Inbox, MachineCheck}
  alias Lagrange.Loop.Steward.{Pause, Policy, Repository}
  alias Lagrange.Loop.Store.{Event, TaskRun}

  @checked MachineCheck.kinds()
  @kinds ~w(harness base_moved stale_approval) ++ @checked
  @per_run 2
  @backoff_minutes 15
  @reason "retried on a moved base"
  @backed_off "retried after its backoff"
  @prefix "machine:"
  @rule "rule:machine"

  @typedoc "One change's head: the runs it waits on, its wait line and its dependants' words."
  @type head :: %{
          case: :moved | :kept | :spent | :agent,
          runs: [struct()],
          line: String.t(),
          blocker: String.t()
        }

  @doc """
  The heads by change of `root` at the base commit `commit`, for the changes
  whose newest code loop in `newest` ended and whose runs neither run nor
  hold a recorded decision. `opts[:policy]` is the steward's policy file,
  `opts[:load]` the host's load, under which a harness park's cause is gone,
  `opts[:retries]` the tries of a task (default #{@per_run}), `opts[:backoff]`
  the minutes after a park before its first retry, doubled at each try
  (default #{@backoff_minutes}), `opts[:host]` what a `Lagrange.Loop.MachineCheck` reads
  of this host, and `opts[:now]` the clock.
  """
  @spec heads(Path.t(), String.t() | nil, %{String.t() => struct()}, keyword()) ::
          %{String.t() => head()}
  def heads(root, commit, newest, opts) do
    parked =
      for {change, runs} <- root |> Inbox.waiting() |> Enum.group_by(& &1.change),
          match?(%{outcome: o} when not is_nil(o), newest[change]),
          Enum.any?(runs, &machine?/1),
          do: {change, runs}

    if parked == [] do
      %{}
    else
      taken = taken(root)

      ctx = Map.put(ctx(opts), :steward, steward_retries?(root, opts))

      for {change, runs} <- parked, not MapSet.member?(taken, change), into: %{} do
        {change, head(root, commit, change, runs, ctx)}
      end
    end
  end

  @doc "Withdraws the runs of a moved `head`; their asks close as retried."
  @spec retry(Path.t(), head()) :: :ok
  def retry(root, %{case: :moved, runs: runs} = head),
    do: Enum.each(runs, &Inbox.withdraw_run(root, &1, Map.get(head, :reason, @reason)))

  @doc """
  Records `resume` by `rule:machine` on each `harness` run past its backoff, and
  each run whose machine check passes now, that
  no restart of its change reaches: its loop lives, or its change also waits on
  another ask. Options as `heads/4`'s. The runs whose tries are spent.
  """
  @spec resume(Path.t(), %{String.t() => head()}, keyword()) :: [struct()]
  def resume(root, heads, opts) do
    ctx = ctx(opts)
    decided = MapSet.new(Delivery.recorded(root), fn {run, _item} -> run.id end)

    for run <- Inbox.waiting(root),
        run.kind in ["harness" | @checked] and run.id not in decided,
        match?(%{case: :agent}, Map.get(heads, run.change, %{case: :agent})),
        tried = tried(root, run.change, run.task),
        tried >= ctx.retries or ready?(root, run, tried, ctx),
        reduce: [] do
      spent ->
        if tried >= ctx.retries do
          [run | spent]
        else
          Decide.decide(root, {:run, run.id}, "resume",
            by: :orchestrator,
            person: @rule,
            surface: "watch"
          )

          spent
        end
    end
  end

  @doc """
  Keeps open one orchestrator item `machine:CAUSE` per cause of the `:spent`
  heads of `heads` and of the `spent` runs of `resume/3`, and closes the rest
  (`coding-loop/FR-10465`); a spent run's own fold item closes into it.
  """
  @spec spent(Path.t(), %{String.t() => head()}, [struct()]) :: :ok
  def spent(root, heads, spent \\ []) do
    runs = spent ++ for {_change, %{case: :spent, runs: runs}} <- heads, run <- runs, do: run
    Enum.each(runs, &Inbox.unfold/1)

    wanted =
      for {cause, runs} <- Enum.group_by(runs, &cause(root, &1)) do
        named = Enum.map_join(runs, ", ", &"#{&1.change} #{&1.task} (#{short(&1)})")

        %{
          kind: "alert",
          addressee: "orchestrator",
          key: @prefix <> cause,
          reason:
            "#{length(runs)} run(s) parked on the machine cause #{cause} spent their retries: " <>
              "#{named}; fix the cause, then answer one run with mix lagrange.loop answer",
          data: %{"cause" => cause, "runs" => Enum.map(runs, & &1.id)}
        }
      end

    Inbox.sync(root, @prefix, wanted)
    :ok
  end

  defp ctx(opts) do
    %{
      load: opts[:load],
      retries: opts[:retries] || @per_run,
      host: opts[:host] || %{per_core: nil, reading: &HostProfile.reading/0},
      backoff: (opts[:backoff] || @backoff_minutes) * 60,
      now: opts[:now] || DateTime.utc_now()
    }
  end

  defp machine?(run), do: run.kind in @kinds

  # The changes whose ask an answer is on its way to: the delivery starts them.
  defp taken(root) do
    running =
      TaskRun
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(state == :running)
      |> Ash.read!()

    decided = for {run, _item} <- Delivery.recorded(root), do: run
    MapSet.new(running ++ decided, & &1.change)
  end

  defp head(root, commit, change, runs, ctx) do
    case Enum.reject(runs, &machine?/1) do
      [run | _] -> agent(run, runs)
      [] -> machine(root, commit, change, runs, ctx)
    end
  end

  defp agent(run, runs) do
    asked = run |> TaskRun.asked() |> String.split("\n") |> hd() |> String.slice(0, 200)

    %{
      case: :agent,
      runs: runs,
      line: "its run #{short(run)} waits on its ask: #{asked}",
      blocker: "whose run #{short(run)} waits on its ask: #{asked}"
    }
  end

  defp machine(root, commit, change, runs, ctx) do
    {run, tried} =
      runs |> Enum.map(&{&1, tried(root, change, &1.task)}) |> Enum.max_by(&elem(&1, 1))

    cond do
      tried >= ctx.retries ->
        said = "its #{ctx.retries} machine retries are spent"

        %{
          case: :spent,
          runs: runs,
          line: "#{said}; run #{short(run)} (#{run.kind}) waits on item #{@prefix}#{run.kind}",
          blocker: "#{said}; run #{short(run)} waits on the orchestrator"
        }

      waiting = Enum.find_value(runs, &waiting(root, &1, ctx)) ->
        %{case: :kept, runs: runs, line: waiting, blocker: waiting}

      not ctx.steward and
          Enum.all?(runs, &(moved?(root, commit, &1) or cleared?(root, &1, ctx.load))) ->
        retrying(:moved, run, runs, tried, ctx)

      Enum.all?(runs, &backed_off?(root, &1, tried, ctx)) ->
        Map.put(retrying(:moved, run, runs, tried, ctx), :reason, @backed_off)

      true ->
        retrying(:kept, run, runs, tried, ctx)
    end
  end

  defp retrying(kind, run, runs, tried, ctx) do
    line = "retrying (#{run.kind}, try #{tried + 1} of #{ctx.retries})"
    %{case: kind, runs: runs, line: line, blocker: line}
  end

  # A retry is a new loop and a new run, so the tries count by task.
  defp tried(root, change, task) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(
      change == ^change and task == ^task and
        ((kind == "skipped" and fragment("?->>'reason'", data) in [^@reason, ^@backed_off]) or
           (kind == "answered" and fragment("?->>'answered_by'", data) == ^@rule))
    )
    |> Ash.count!()
  end

  # `coding-loop/FR-476`'s test on the base commit the park recorded.
  defp moved?(root, commit, run) do
    base = park(root, run)[:base]
    is_binary(base) and commit != base and Git.ancestor?(root, base, commit)
  end

  # `coding-loop/FR-10465`: the watch retries a machine park by itself once
  # `backoff * 2^tried` seconds passed since the park, whatever the steward does.
  defp backed_off?(root, run, tried, ctx) do
    at = park(root, run)[:at] || run.inserted_at
    DateTime.diff(ctx.now, at) >= ctx.backoff * Integer.pow(2, tried)
  end

  defp ready?(root, %{kind: kind} = run, _tried, ctx) when kind in @checked,
    do: waiting(root, run, ctx) == nil

  defp ready?(root, run, tried, ctx), do: backed_off?(root, run, tried, ctx)

  # `coding-loop/FR-2062`: read on the host the loop runs on now, this watch's.
  defp waiting(root, run, ctx) do
    with evidence when is_binary(evidence) <- MachineCheck.waiting(run.kind, root, ctx.host),
         do: "waiting: #{run.kind}: #{evidence}"
  end

  # `coding-loop/FR-1946`: a harness park's cause is gone once the host's load is
  # under its cores and its disk over the floor; the watch retries it with no answer.
  defp cleared?(root, %{kind: "harness"}, load) do
    is_number(load) and load < Gatehouse.HeavyRun.Seat.load_cpus() and
      match?(:ok, Gatehouse.Disk.status(:precommit, root: root))
  end

  defp cleared?(_root, %{kind: kind}, _load), do: kind in @checked

  # The park's verdict row: the base commit it recorded, its time and its cause.
  defp park(root, run) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(task_run_id == ^run.id and kind == "verdict")
    |> Ash.Query.sort([inserted_at: :desc, seq: :desc], prepend?: true)
    |> Ash.Query.limit(1)
    |> Ash.read_one!()
    |> case do
      %{data: data, inserted_at: at} ->
        cause = data["class"] || data["cause"] || data["environment"]
        %{base: data["base"], at: at, cause: cause}

      _ ->
        %{}
    end
  end

  defp cause(root, run), do: park(root, run)[:cause] || run.kind

  # Whether the steward retries this repository's machine parks: its policy
  # reads, holds a `retry` entry for it, and no hold stops it.
  defp steward_retries?(root, opts) do
    with nil <- Pause.held(root),
         {:ok, policy} <- Policy.read(Policy.path(opts)) do
      name = Repository.name(root)
      Enum.any?(policy.entries, &(&1.action == :retry and &1.repo == name))
    else
      _ -> false
    end
  end

  defp short(run), do: String.slice(run.id, 0, 8)
end
