# protects: coding-loop/FR-691 a gate run checks its worktree's dependencies, warm build and disk before it takes a seat, fetches dependencies once when that is the only gap and refuses any other cause with no ticket; coding-loop/FR-692 a gate run removes its /tmp/gl-* run directory and a sweep removes those older than 24 hours
defmodule Lagrange.Loop.ReadyWorktreeTest do
  use Lagrange.Loop.Case, async: true

  alias Gatehouse.Tests.Lanes
  alias Lagrange.Loop.Gate

  @gib 1024 * 1024 * 1024
  @mismatch """
  Unchecked dependencies for environment test:
  * lagrange (https://example.invalid/lagrange.git - 6c7f0bad)
    lock mismatch: the dependency is out of date. To fetch locked version run "mix deps.get"
  ** (Mix) Can't continue due to errors on dependencies
  """

  # The gate command: it writes `ticket` when it starts, standing for the
  # seat's queue ticket, and passes.
  defp gate!(dir) do
    path = Path.join(dir, "gate.sh")
    File.write!(path, "#!/bin/sh\necho started >> #{Path.join(dir, "ticket")}\nexit 0\n")
    File.chmod!(path, 0o755)
    path
  end

  # A mix stand-in for the readiness check: `deps.loadpaths` fails with
  # the lock mismatch until a `deps.get` ran (`fetch_fixes: false` keeps it failing).
  defp mix_stub(dir, fetch_fixes \\ true) do
    test = self()

    fn ["mix" | args], ^dir, _env ->
      send(test, {:mix, args, File.exists?(Path.join(dir, "ticket"))})

      case args do
        ["deps.get"] ->
          if fetch_fixes, do: File.write!(Path.join(dir, "fetched"), "")
          {"", 0}

        ["deps.loadpaths" | _] ->
          if File.exists?(Path.join(dir, "fetched")), do: {"", 0}, else: {@mismatch, 1}
      end
    end
  end

  defp check(root, dir, ready) do
    Gate.check(root, "precommit", "main",
      command: [gate!(dir)],
      log_dir: Path.join(dir, "logs"),
      ready: ready
    )
  end

  defp mix_calls do
    receive do
      {:mix, args, ticket?} -> [{args, ticket?} | mix_calls()]
    after
      0 -> []
    end
  end

  @tag scenario: "coding-loop/FR-691/S1"
  test "unfetched dependencies are fetched before the run takes a ticket, and the run is queued",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    check = check(root, dir, cmd: mix_stub(root), free: 10 * @gib)

    assert [
             {["deps.loadpaths", "--no-compile"], false},
             {["deps.get"], false},
             {["deps.loadpaths", "--no-compile"], false}
           ] = mix_calls()

    assert File.read!(Path.join(dir, "ticket")) == "started\n"
    assert %{passed: true, environment: nil} = check
  end

  @tag scenario: "coding-loop/FR-691/S2"
  test "a full disk is refused at once, with the floor named and no ticket", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    check = check(root, dir, cmd: mix_stub(root), free: 12 * 1024 * 1024)

    assert mix_calls() == []
    refute File.exists?(Path.join(dir, "ticket"))
    assert %{passed: false, environment: :disk, findings: [], fix: fix} = check
    assert fix =~ "12 MiB free"
    assert fix =~ "below the 1 GiB floor of precommit"
    assert File.read!(check.log) =~ "below the 1 GiB floor"
  end

  @tag scenario: "coding-loop/FR-691/S1"
  test "dependencies a fetch does not mend are refused after one fetch, with no ticket",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    check = check(root, dir, cmd: mix_stub(root, false), free: 10 * @gib)

    assert [_, {["deps.get"], false}, _] = mix_calls()
    refute File.exists?(Path.join(dir, "ticket"))
    assert %{passed: false, environment: :not_ready, fix: fix} = check
    assert fix =~ "lock mismatch"
  end

  test "a build whose links into deps dangle is refused with its fix, with no ticket",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    File.mkdir_p!(Path.join(root, "_build/test/lib/dep_a"))
    File.ln_s!("../../../../deps/dep_a/priv", Path.join(root, "_build/test/lib/dep_a/priv"))

    check = check(root, dir, cmd: fn _argv, _dir, _env -> {"", 0} end, free: 10 * @gib)

    refute File.exists?(Path.join(dir, "ticket"))
    assert %{passed: false, environment: :not_ready, fix: fix} = check
    assert fix =~ "dep_a"
  end

  test "ready: false queues as before", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    assert %{passed: true} = check(root, dir, false)
    assert mix_calls() == []
    assert File.exists?(Path.join(dir, "ticket"))
  end

  @tag scenario: "coding-loop/FR-692/S1"
  test "an orphaned run directory is swept", %{dir: dir} do
    now = System.os_time(:second)
    old = Path.join(dir, "gl-1-1")
    fresh = Path.join(dir, "gl-1-2")
    other = Path.join(dir, "kept-1")

    for path <- [old, fresh, other], do: File.mkdir_p!(Path.join(path, "lane-0"))
    File.touch!(old, now - 25 * 3600)
    File.touch!(other, now - 25 * 3600)

    assert Lanes.sweep_run_dirs(dir, now) == [old]
    refute File.exists?(old)
    assert File.dir?(fresh)
    assert File.dir?(other)
  end

  @tag scenario: "coding-loop/FR-692/S2"
  test "a green run removes its directory, a red run keeps it", %{dir: dir} do
    seen =
      Lanes.with_run_dir(dir, fn run ->
        File.write!(Path.join(run, "lane.log"), "ok")
        run
      end)

    assert Path.basename(seen) =~ ~r/^gl-\d+-\d+$/
    refute File.exists?(seen)

    assert_raise RuntimeError, fn ->
      Lanes.with_run_dir(dir, fn run ->
        send(self(), {:run, run})
        raise "red"
      end)
    end

    assert_received {:run, run}
    assert File.exists?(run)
  end
end
