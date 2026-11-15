defmodule Gatehouse.OpenSpec.LandQueueTest do
  # protects: coding-loop/FR-155 - one lander per repository lands queued branches in order
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Land

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "repo")
    put(main, "README.md", "fixture\n")
    git_init(main)
    commit(main, "init")

    a = lane(main, dir, "a")
    b = lane(main, dir, "b")
    {:ok, log} = Agent.start_link(fn -> [] end)
    {:ok, dir: dir, main: main, a: a, b: b, log: log}
  end

  # A linked worktree on `lane/NAME` with one commit adding `NAME.txt`.
  defp lane(main, dir, name) do
    path = Path.join([dir, "wt", name])
    git(main, ["worktree", "add", "-q", "-b", "lane/" <> name, path, "main"])
    put(path, name <> ".txt", name <> "\n")
    commit(path, "Add " <> name)
    path
  end

  # The step-runner seam: each finish-gate step logs its start and end, so a
  # test sees whether two of them overlapped, and passes. With `test`, a step
  # first tells the test it started and waits for the test's `:go`, so the
  # test acts while a finish gate runs.
  defp seam(log, test \\ nil) do
    fn step, entry, _lane ->
      started = System.monotonic_time(:microsecond)
      Agent.update(log, &[{:start, step, entry["branch"], started} | &1])

      if test do
        send(test, {:gate, self(), step, entry["branch"]})

        receive do
          :go -> :ok
        end
      end

      ended = System.monotonic_time(:microsecond)
      Agent.update(log, &[{:end, step, entry["branch"], ended} | &1])
      :ok
    end
  end

  defp go do
    assert_receive {:gate, pid, _step, _branch}, 10_000
    send(pid, :go)
  end

  defp gates(log) do
    events = log |> Agent.get(& &1) |> Enum.reverse()

    for {:start, step, branch, from} <- events do
      [to] = for {:end, ^step, ^branch, at} <- events, do: at
      {step, branch, from, to}
    end
  end

  defp merges(main) do
    {out, 0} = System.cmd("git", ~w(log --merges --reverse --format=%s main), cd: main)
    String.split(out, "\n", trim: true)
  end

  defp head(path) do
    {out, 0} = System.cmd("git", ~w(rev-parse HEAD), cd: path)
    String.trim(out)
  end

  defp toplevel(path) do
    {out, 0} = System.cmd("git", ~w(rev-parse --show-toplevel), cd: path)
    String.trim(out)
  end

  defp lock_path(main), do: Path.join([main, ".git", "lagrange", "land", "lander.json"])

  defp write_lock(main, lock) do
    File.mkdir_p!(Path.dirname(lock_path(main)))
    File.write!(lock_path(main), JSON.encode!(lock))
  end

  # The pid of a shell that has already exited: `System.cmd/2` returns after it ends, so the
  # pid names no live process (a Port's os_pid can be gone before Port.info/2 reads it).
  defp dead_pid do
    {out, 0} = System.cmd("/bin/sh", ["-c", "echo $$"])
    String.trim(out)
  end

  @tag scenario: "coding-loop/FR-155/S1"
  test "two orchestrators, one lander: the second run returns at once and the first lands A then B",
       ctx do
    assert {:ok, _} = Land.enqueue(ctx.a, "lane/a", change: "a")
    assert {:ok, _} = Land.enqueue(ctx.b, "lane/b", change: "b")

    test = self()
    lander = Task.async(fn -> Land.run(ctx.a, steps: seam(ctx.log, test)) end)
    assert_receive {:gate, gate, :handback, "lane/a"}, 10_000

    assert {0, text} = Land.command(ctx.b, ["run"], steps: seam(ctx.log))
    assert text =~ "pid #{System.pid()}"
    assert text =~ "2 queued"

    send(gate, :go)
    for _ <- 1..3, do: go()

    assert {:ok, outcomes} = Task.await(lander, 30_000)
    assert Enum.map(outcomes, & &1["branch"]) == ["lane/a", "lane/b"]
    assert merges(ctx.main) == ["Land a", "Land b"]
    assert Land.queue(ctx.main) == []
    refute File.exists?(lock_path(ctx.main))

    windows = gates(ctx.log)
    assert length(windows) == 4

    for {s1, b1, f1, t1} <- windows, {s2, b2, f2, t2} <- windows, {s1, b1} != {s2, b2} do
      refute f1 < t2 and f2 < t1, "finish gates overlap: #{s1} #{b1} and #{s2} #{b2}"
    end
  end

  @tag scenario: "coding-loop/FR-155/S2"
  test "a dead lander's lock is taken, the entry lands and the lock is removed", ctx do
    write_lock(ctx.main, %{"pid" => dead_pid(), "started" => "Thu Jan  1 00:00:00 1970"})
    assert {:ok, _} = Land.enqueue(ctx.a, "lane/a", change: "a")

    assert {:ok, [%{"outcome" => "landed"}]} = Land.run(ctx.main, steps: seam(ctx.log))
    assert merges(ctx.main) == ["Land a"]
    refute File.exists?(lock_path(ctx.main))
  end

  @tag scenario: "coding-loop/FR-155/S3"
  test "a live pid with another start time is a stale lock", ctx do
    write_lock(ctx.main, %{"pid" => System.pid(), "started" => "Thu Jan  1 00:00:00 1970"})
    assert {:ok, _} = Land.enqueue(ctx.a, "lane/a", change: "a")

    assert {:ok, [%{"outcome" => "landed"}]} = Land.run(ctx.main, steps: seam(ctx.log))
    assert merges(ctx.main) == ["Land a"]
  end

  @tag scenario: "coding-loop/FR-155/S5"
  test "enqueue twice: the entry keeps its place and names the new head", ctx do
    assert {:ok, _} = Land.enqueue(ctx.a, "lane/a", change: "a")
    assert {:ok, _} = Land.enqueue(ctx.b, "lane/b", change: "b")

    put(ctx.a, "a2.txt", "more\n")
    commit(ctx.a, "More a")

    assert {0, _} = Land.command(ctx.a, ["enqueue"], [])

    assert [first, second] = Land.queue(ctx.main)
    assert {first["branch"], second["branch"]} == {"lane/a", "lane/b"}
    assert first["head"] == head(ctx.a)
    assert first["change"] == "a"
    assert first["lane"] == toplevel(ctx.a)
  end
end
