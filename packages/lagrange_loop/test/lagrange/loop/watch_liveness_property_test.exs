# protects: coding-loop/FR-10327 and coding-loop/FR-10329 over random sequences of limit hits,
# holds, answers on this or another host or boot, crashes and clock moves: after the largest
# bound every run ended, runs under a live owner or waits on its ask, every self-lifting hold
# is lifted and every other expired hold waits on an open critical person item.
defmodule Lagrange.Loop.WatchLivenessPropertyTest do
  use Lagrange.Loop.Case, async: true
  use ExUnitProperties

  require Ash.Query

  alias Lagrange.Loop.{HoldExpiry, LimitHold, Reap}
  alias Lagrange.Loop.Store.{Event, Hold, Item, Lease, Loop, TaskRun}

  @lifts ["itself when the machine has room", "resume", "repair", "landed:x", "no-such-form"]
  @week 8 * 24 * 60

  defp command do
    one_of([
      tuple({constant(:limit), integer(1..300)}),
      tuple({constant(:hold), member_of(@lifts)}),
      tuple({constant(:answered), member_of([:live, :other_host, :old_boot, :dead])}),
      constant(:crash),
      tuple({constant(:clock), integer(1..600)})
    ])
  end

  defp dead_pid do
    {pid, 0} = System.cmd("sh", ["-c", "echo $$"])
    String.trim(pid)
  end

  defp mark(kind) do
    [host, boot | _] = String.split(Lease.holder(), "/")
    {started, 0} = System.cmd("ps", ["-o", "lstart=", "-p", System.pid()])

    live = %{
      "pid" => System.pid(),
      "started" => String.trim(started),
      "host" => host,
      "boot" => boot
    }

    case kind do
      :live -> live
      :other_host -> %{live | "host" => "gone-host"}
      :old_boot -> %{live | "boot" => "old-boot"}
      :dead -> %{live | "pid" => dead_pid()}
    end
  end

  defp run!(root, outcome) do
    change = "c#{System.unique_integer([:positive])}"
    loop = Ash.create!(Loop, %{repo_root: root, changes: [change], base: "main"}, action: :start)
    Ash.update!(loop, %{outcome: outcome}, action: :finish)

    Ash.create!(
      TaskRun,
      %{
        loop_id: loop.id,
        repo_root: root,
        change: change,
        task: "1.1",
        branch: "loop/" <> change
      },
      action: :start
    )
  end

  defp step(_root, {:limit, minutes}, state) do
    account = "acct-#{System.unique_integer([:positive])}"
    LimitHold.place(account, DateTime.add(DateTime.utc_now(), minutes * 60), "refused", "loop")
    %{state | accounts: [account | state.accounts]}
  end

  defp step(root, {:hold, lifts}, state) do
    Ash.create!(Hold, %{repo_root: root, target: "all", reason: "r", by: "loop", lifts: lifts},
      action: :place
    )

    state
  end

  defp step(root, {:answered, kind}, state) do
    run = root |> run!(:waiting) |> Ash.update!(%{ask: "which table?"}, action: :park)

    Ash.create!(
      Event,
      %{
        loop_id: run.loop_id,
        task_run_id: run.id,
        repo_root: root,
        change: run.change,
        task: "1.1",
        kind: "answered",
        data: Map.merge(%{"task" => "1.1", "answer" => "go on"}, mark(kind))
      },
      action: :record
    )

    Ash.update!(run, %{}, action: :resume)
    if kind == :live, do: %{state | live: [run.id | state.live]}, else: state
  end

  defp step(root, :crash, state) do
    run!(root, :failed)
    state
  end

  defp step(_root, {:clock, minutes}, state),
    do: %{state | now: DateTime.add(state.now, minutes * 60)}

  defp watch(root, now) do
    Reap.reap(root)
    HoldExpiry.tick(root, now)
  end

  @tag scenario: "coding-loop/FR-10327/S2"
  property "coding-loop/FR-10327/S2 every run and hold ends or waits on a person", %{dir: dir} do
    check all(commands <- list_of(command(), min_length: 5, max_length: 30), max_runs: 20) do
      root = Path.join(dir, "r#{System.unique_integer([:positive])}")
      start = %{now: DateTime.utc_now(), accounts: [], live: []}

      state =
        Enum.reduce(commands, start, fn command, state ->
          state = step(root, command, state)
          watch(root, state.now)
          state
        end)

      after_bounds = DateTime.add(state.now, @week * 60)
      watch(root, after_bounds)

      for run <- TaskRun |> Ash.Query.filter(repo_root == ^root) |> Ash.read!() do
        case run.state do
          :running -> assert run.id in state.live
          :waiting -> assert run.ask not in [nil, ""]
          _ended -> :ok
        end
      end

      items =
        Item
        |> Ash.Query.filter(repo_root == ^root and is_nil(closed_at))
        |> Ash.Query.load(:severity)
        |> Ash.read!()
        |> Map.new(&{&1.key, &1})

      for hold <- Hold |> Ash.Query.for_read(:active) |> Ash.read!(),
          hold.repo_root == root or String.starts_with?(hold.target, "limit:acct-") do
        refute String.starts_with?(hold.lifts, "itself")
        assert %{severity: "critical", addressee: "person"} = items["hold-expired:" <> hold.id]
      end

      for account <- state.accounts, do: assert(LimitHold.until(account) == nil)
    end
  end
end
