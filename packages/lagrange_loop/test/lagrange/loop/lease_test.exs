defmodule Lagrange.Loop.LeaseTest do
  # protects: coding-loop/FR-301 a running loop renews its key, the watch
  # reaps a running loop whose key lapsed even while its process lives, and a
  # parked loop's key never lapses.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Lease.Keeper
  alias Lagrange.Loop.Store.{Fence, Lease, Loop, LoopMove, TaskRun}
  alias Lagrange.Loop.Worktree

  @one %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/a.ex`"])})}

  defp start!(root, owner) do
    {:ok, loop} =
      LoopMove.start(%{
        repo_root: root,
        changes: ["c"],
        base: "main",
        kind: "code",
        owner: owner
      })

    loop
  end

  # The key's times as the database holds them, `renewed` and `expires`
  # seconds from now (`nil` for no expiry).
  defp lease_times!(loop, renewed, expires) do
    at = &(&1 && DateTime.add(DateTime.utc_now(), &1))

    Lagrange.Loop.Repo.query!(
      "UPDATE loop_leases SET renewed_at = $2, expires_at = $3 WHERE loop_id = $1",
      [Ecto.UUID.dump!(loop.id), at.(renewed), at.(expires)]
    )
  end

  defp leases(root), do: Lease |> Ash.read!() |> Enum.filter(&(&1.repo_root == root))

  defp dead_pid do
    {pid, 0} = System.cmd("sh", ["-c", "echo $$"])
    String.trim(pid)
  end

  @tag scenario: "coding-loop/FR-301/S1"
  test "a renewed lease is not reaped", %{dir: dir} do
    root = repo!(dir, @one)
    a = start!(root, System.pid())

    Lagrange.Loop.Repo.query!(
      "UPDATE loops SET inserted_at = now() - interval '900 seconds' WHERE id = $1",
      [Ecto.UUID.dump!(a.id)]
    )

    lease_times!(a, -20, 280)

    tick(root)

    assert Ash.get!(Loop, a.id).outcome == nil
    assert events(a, "orphaned") == []
    assert [%{loop_id: id, change: "c"}] = leases(root)
    assert id == a.id
  end

  @tag scenario: "coding-loop/FR-301/S2"
  test "a lapsed lease is reaped while its process id lives", %{dir: dir} do
    root = repo!(dir, @one)
    a = start!(root, System.pid())
    short = String.slice(a.id, 0, 8)
    branch = Worktree.branch("c", short)
    worktree = Path.join([Path.dirname(root), "worktrees", short])
    git!(root, ["worktree", "add", "-q", "-b", branch, worktree, "main"])
    a = Ash.update!(a, %{worktree: worktree}, action: :place)
    write!(worktree, "lib/a.ex", "half done")

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: a.id, repo_root: root, change: "c", task: "1.1", branch: branch},
        action: :start
      )

    lease_times!(a, -400, -100)
    [%{holder: holder, renewed_at: renewed}] = leases(root)

    tick(root)

    assert Ash.get!(Loop, a.id).outcome == :failed
    assert [%{data: data}] = events(a, "orphaned")
    assert data["holder"] == holder
    assert data["renewed_at"] == DateTime.to_iso8601(renewed)
    assert data["reason"] == "lease lapsed"
    assert data["harness"] == true
    assert [%{data: %{"orphaned" => true, "harness" => true}}] = events(a, "reaped")

    parked = Ash.get!(TaskRun, run.id)
    assert parked.state == :waiting
    assert parked.ref == "refs/loop/#{String.slice(run.id, 0, 8)}/1.1"
    assert git!(root, ["show", parked.ref <> ":lib/a.ex"]) == "half done"
    assert leases(root) == []
  end

  @tag scenario: "coding-loop/FR-301/S4"
  test "a parked loop does not lapse", %{dir: dir} do
    root = repo!(dir, @one)
    a = start!(root, dead_pid())

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: a.id, repo_root: root, change: "c", task: "1.1", branch: "b"},
        action: :start
      )

    Ash.update!(run, %{ask: "which lot?"}, action: :park)
    {:ok, a} = LoopMove.park(a)
    assert [%{expires_at: nil}] = leases(root)
    lease_times!(a, -2 * 86_400, nil)

    tick(root)

    assert Ash.get!(Loop, a.id).outcome == :waiting
    assert events(a, "orphaned") == []
    assert [%{loop_id: id}] = leases(root)
    assert id == a.id
  end

  @tag scenario: "coding-loop/FR-301/S3"
  test "a reaped loop's late write is refused", %{dir: dir} do
    root = repo!(dir, @one)
    a = start!(root, System.pid())

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: a.id, repo_root: root, change: "c", task: "1.1", branch: "b"},
        action: :start
      )

    LoopMove.finish(a, :failed)
    b = start!(root, System.pid())
    callers = [self() | Process.get(:"$callers", [])]

    {runner, ref} =
      spawn_monitor(fn ->
        Process.put(:"$callers", callers)
        Fence.hold(a.id, 1)
        Ash.update!(run, %{}, action: :converge)
      end)

    assert_receive {:DOWN, ^ref, :process, ^runner, {%Ash.Error.Invalid{} = error, _}}, 10_000

    assert Exception.message(error) =~
             "fenced: loop #{a.id} writes at epoch 1, the key is at 1, held by loop #{b.id}"

    assert Ash.get!(TaskRun, run.id).state == :running
    assert Ash.get!(Loop, b.id).outcome == nil
    assert [%{loop_id: id, epoch: 1}] = leases(root)
    assert id == b.id
    assert [%{data: data}] = events(a, "fenced")
    assert data["loop"] == a.id
    assert data["epoch"] == 1
    assert data["held"] == 1
    assert data["holder"] == b.id
  end

  # The key moves after the write's changeset is built and before its row is
  # written: only a check inside the write's transaction sees it.
  @tag scenario: "coding-loop/FR-301/S3"
  test "a key moved between the changeset and the write fences it", %{dir: dir} do
    root = repo!(dir, @one)
    a = start!(root, System.pid())

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: a.id, repo_root: root, change: "c", task: "1.1", branch: "b"},
        action: :start
      )

    move = fn changeset ->
      Lagrange.Loop.Repo.query!("UPDATE loop_leases SET epoch = 2 WHERE loop_id = $1", [
        Ecto.UUID.dump!(a.id)
      ])

      changeset
    end

    Fence.hold(a.id, 1)

    result =
      try do
        run
        |> Ash.Changeset.for_update(:converge, %{})
        |> Ash.Changeset.before_action(move, prepend?: true)
        |> Ash.update()
      after
        Fence.release()
      end

    assert {:error, %Ash.Error.Invalid{} = error} = result
    assert Exception.message(error) =~ "fenced: loop #{a.id} writes at epoch 1, the key is at 2"
    assert Ash.get!(TaskRun, run.id).state == :running
    assert [%{data: %{"epoch" => 1, "held" => 2}}] = events(a, "fenced")
  end

  test "the keeper renews the keys of its epoch and exits once they are gone", %{dir: dir} do
    root = repo!(dir, @one)
    a = start!(root, System.pid())
    lease_times!(a, -200, 100)
    Process.flag(:trap_exit, true)

    keeper = Keeper.start_link(a.id, 1, 300, renew_every: 50)

    assert_eventually(fn ->
      hd(leases(root)).expires_at > DateTime.add(DateTime.utc_now(), 250)
    end)

    LoopMove.finish(a, :failed)
    assert_receive {:EXIT, ^keeper, {:reaped, id}}, 5_000
    assert id == a.id
  end

  defp assert_eventually(fun, tries \\ 100) do
    cond do
      fun.() ->
        :ok

      tries == 0 ->
        flunk("the condition never held")

      true ->
        receive do
        after
          50 -> assert_eventually(fun, tries - 1)
        end
    end
  end
end
