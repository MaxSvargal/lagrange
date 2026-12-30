defmodule Lagrange.Loop.StopTest do
  # protects: the operator stops one loop's running run without pausing the
  # loop: the unit ends, the run's commits and worktree stay, the claim is
  # kept or released as asked, a hold keeps the watch off a change worked
  # outside the loop, and the stopped loop is never retried as an orphan.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Claims, Log, Status, Stop, Worktree}
  alias Lagrange.Loop.Store.{Hold, Loop, TaskRun}

  # A product with change `c` approved and startable, a claims remote, and
  # a live loop on `c` run by unit `lagrange-loop-<run>` whose branch holds
  # two task commits, with its open task run and the loop host's claim.
  defp fixture(dir, opts \\ []) do
    meta = Keyword.get(opts, :meta, "status: approved\n")
    root = repo!(dir, %{"c" => planned(meta)}, Keyword.take(opts, [:config]))
    remote = Path.join(dir, "shared.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", remote])
    git!(root, ["remote", "add", "server", remote])
    git!(root, ["push", "-q", "server", "main"])

    loop =
      Ash.create!(Loop, %{repo_root: root, changes: ["c"], base: "main", kind: "code"},
        action: :start
      )

    run = String.slice(loop.id, 0, 8)
    unit = "lagrange-loop-" <> run
    worktree = Path.join([Path.dirname(root), "worktrees", run])
    branch = Worktree.branch("c", run)
    git!(root, ["worktree", "add", "-q", "-b", branch, worktree, "main"])

    for file <- ["lib/a.ex", "lib/b.ex"] do
      write!(worktree, file, file)
      git!(worktree, ["add", "-A"])
      git!(worktree, ["commit", "-q", "-m", "c: #{file}"])
    end

    loop = Ash.update!(loop, %{worktree: worktree, owner: unit}, action: :place)

    task =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: branch},
        action: :start
      )

    assert Claims.claim(root, "c", Claims.loop(root)) == :ok
    bin = units!(dir, unit)

    %{
      root: root,
      remote: remote,
      loop: loop,
      run: run,
      unit: unit,
      worktree: worktree,
      branch: branch,
      task: task,
      bin: bin
    }
  end

  # A `systemctl` that answers `ActiveState` from the unit's state file and
  # records each `stop`, which leaves the unit inactive unless `stuck` exists.
  defp units!(dir, unit) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(Path.join(bin, "units"))
    File.write!(Path.join([bin, "units", unit]), "active\n")

    path = Path.join(bin, "systemctl")

    File.write!(path, """
    #!/bin/sh
    for u; do :; done
    case "$*" in
      *ActiveState*) cat "#{bin}/units/$u" 2>/dev/null || echo inactive ;;
      *" stop "*) echo "stop $u" >> "#{bin}/stops"; [ -e "#{bin}/stuck" ] || echo inactive > "#{bin}/units/$u" ;;
    esac
    """)

    File.chmod!(path, 0o755)
    bin
  end

  defp state(f), do: f.bin |> Path.join("units/#{f.unit}") |> File.read!() |> String.trim()

  defp stops(f) do
    case File.read(Path.join(f.bin, "stops")) do
      {:ok, text} -> text
      {:error, :enoent} -> ""
    end
  end

  defp stop(f, opts),
    do: Stop.run(f.root, f.run, [path: f.bin] ++ opts)

  defp claim_ref(f),
    do: git!(Path.dirname(f.remote), ["--git-dir", f.remote, "for-each-ref", "refs/claims/c"])

  defp worktrees(root), do: git!(root, ["worktree", "list", "--porcelain"])

  defp holds(root) do
    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.read!()
    |> Enum.filter(&(&1.repo_root == root and &1.target == "change:c"))
  end

  defp mix_loop(root, bin, args) do
    LagrangeTestKit.Env.with_env(%{"PATH" => bin <> ":" <> System.get_env("PATH", "")})
    LagrangeTestKit.Shell.capture()
    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(args) end)
  end

  describe "coding-loop/FR-395" do
    @tag scenario: "coding-loop/FR-395/S1"
    test "a running loop is stopped and its commits stay", %{dir: dir} do
      f = fixture(dir)
      tip = git!(f.root, ["rev-parse", f.branch])
      listing = worktrees(f.root)

      mix_loop(f.root, f.bin, [
        "stop",
        "--loop",
        f.run,
        "--by",
        "orchestrator",
        "--reason",
        "worked locally"
      ])

      assert state(f) == "inactive"
      assert stops(f) =~ "stop #{f.unit}"
      loop = Ash.get!(Loop, f.loop.id)
      assert loop.outcome == :stopped

      assert [ended] = events(loop, "loop_ended")
      assert ended.data["outcome"] == "stopped"
      assert ended.data["by"] == "orchestrator"
      assert ended.data["reason"] == "worked locally"

      assert git!(f.root, ["rev-parse", f.branch]) == tip
      assert subjects(f.root, f.branch) == ["c: lib/a.ex", "c: lib/b.ex"]
      assert worktrees(f.root) == listing
      assert File.dir?(f.worktree)
      assert Ash.get!(TaskRun, f.task.id).state == :waiting

      assert [intervention] = events(loop, "intervention")
      assert intervention.data["command"] == "stop"
    end

    @tag scenario: "coding-loop/FR-395/S2"
    test "the claim stays by default", %{dir: dir} do
      f = fixture(dir)

      assert {:ok, _} = stop(f, by: "orchestrator")

      assert Claims.read(f.root)["c"] =~ Claims.loop(f.root) <> " on "

      assert Status.report(f.root) =~
               ~r/^Claims:\n  c: claimed by #{Regex.escape(Claims.loop(f.root))} on /m
    end

    @tag scenario: "coding-loop/FR-395/S3"
    test "--release drops the claim", %{dir: dir} do
      f = fixture(dir)
      tip = git!(f.root, ["rev-parse", f.branch])

      assert {:ok, _} = stop(f, release: true)

      assert claim_ref(f) == ""
      assert git!(f.root, ["rev-parse", f.branch]) == tip
    end

    @tag scenario: "coding-loop/FR-395/S4"
    test "an unknown or ended loop", %{dir: dir} do
      f = fixture(dir)
      Ash.update!(f.loop, %{outcome: :converged}, action: :finish)

      assert {:error, ended} = stop(f, [])
      assert ended =~ "loop #{f.run} already ended converged"

      error =
        assert_raise Mix.Error, fn -> mix_loop(f.root, f.bin, ["stop", "--loop", "ffffffff"]) end

      assert error.message =~ "no live loop starts with ffffffff"
      assert stops(f) == ""
      assert state(f) == "active"
      assert events(f.loop, "intervention") == []
    end

    @tag scenario: "coding-loop/FR-395/S5"
    test "a unit that will not stop", %{dir: dir} do
      f = fixture(dir)
      File.write!(Path.join(f.bin, "stuck"), "")

      assert {:error, text} = stop(f, release: true, timeout: 300)

      assert text =~ "unit #{f.unit} is still active"
      assert Ash.get!(Loop, f.loop.id).outcome == nil
      assert events(f.loop, "intervention") == []
      assert events(f.loop, "loop_ended") == []
      assert Ash.get!(TaskRun, f.task.id).state == :running
      assert claim_ref(f) =~ "refs/claims/c"
    end
  end

  describe "coding-loop/FR-396" do
    @tag scenario: "coding-loop/FR-396/S1"
    test "the watch stays off the held change", %{dir: dir} do
      f = fixture(dir)

      assert {:ok, _} = stop(f, hold: "c", release: true, by: "orchestrator")

      for _ <- 1..2 do
        assert tick(f.root).start == []
        refute_received {:started, "code", ["c"], _}
        assert claim_ref(f) == ""
      end

      assert [hold] = holds(f.root)
      assert hold.by == "orchestrator"
      assert hold.reason =~ "stop --hold: c is worked outside the loop"

      assert Status.report(f.root) =~
               "  change:c: set by orchestrator: stop --hold: c is worked outside the loop; lift with mix lagrange.loop resume --change c"
    end

    @tag scenario: ["coding-loop/FR-396/S2", "coding-loop/FR-12423/S1"]
    test "resume --change hands the change back", %{dir: dir} do
      f = fixture(dir)
      assert {:ok, _} = stop(f, hold: "c", release: true)
      assert tick(f.root).start == []

      mix_loop(f.root, f.bin, ["resume", "--change", "c"])

      assert holds(f.root) == []

      assert [_] =
               Lagrange.Loop.Store.Event
               |> Ash.Query.for_read(:in_repo, %{repo_root: f.root})
               |> Ash.read!()
               |> Enum.filter(&(&1.kind == "intervention" and &1.data["command"] == "resume"))

      assert tick(f.root).start == [["c"]]
      assert_received {:started, "code", ["c"], opts}
      assert opts[:from]["c"] == f.branch
    end

    @tag scenario: "coding-loop/FR-12423/S2"
    test "resume --change hands back a change already in progress", %{dir: dir} do
      f = fixture(dir, meta: "status: in-progress\n")
      assert {:ok, _} = stop(f, hold: "c", release: true)
      assert tick(f.root).start == []

      mix_loop(f.root, f.bin, ["resume", "--change", "c"])

      assert tick(f.root).start == [["c"]]
      assert_received {:started, "code", ["c"], _}
    end

    @tag scenario: "coding-loop/FR-396/S3"
    test "a change the loop does not run", %{dir: dir} do
      f = fixture(dir)

      assert {:error, text} = stop(f, hold: "other")

      assert text =~ "other"
      assert state(f) == "active"
      assert stops(f) == ""
      assert Ash.get!(Loop, f.loop.id).outcome == nil

      assert Hold |> Ash.read!() |> Enum.filter(&(&1.repo_root == f.root)) == []
    end
  end

  describe "coding-loop/FR-397" do
    @tag scenario: "coding-loop/FR-397/S1"
    test "no orphan and no retry for a stopped loop", %{dir: dir} do
      f = fixture(dir, config: "[health: [unit_retries: 1]]")
      assert {:ok, _} = stop(f, hold: "c")
      assert state(f) == "inactive"

      for _ <- 1..2 do
        assert tick(f.root, path: f.bin <> ":" <> System.get_env("PATH", "")).start == []
      end

      refute_received {:started, _, _, _}
      assert events(f.loop, "orphaned") == []
      assert Ash.get!(Loop, f.loop.id).outcome == :stopped
      refute Enum.any?(Lagrange.Loop.Inbox.items(f.root), &(&1.kind == "orphaned"))
    end

    @tag scenario: "coding-loop/FR-397/S1"
    test "a stopped loop's kept claim keeps the watch off until it is released", %{dir: dir} do
      f = fixture(dir)
      assert {:ok, _} = stop(f, [])

      decision = tick(f.root)
      assert decision.start == []
      assert {"c", reason} = List.keyfind(decision.waiting, "c", 0)
      assert reason =~ "claim held by #{Claims.loop(f.root)} on "
      assert reason =~ "release --force c"
      assert claim_ref(f) =~ "refs/claims/c"

      assert {:dropped, _} = Claims.release(f.root, "c", "elsewhere", true)
      assert tick(f.root).start == [["c"]]
      assert_received {:started, "code", ["c"], opts}
      assert opts[:from]["c"] == f.branch
    end

    @tag scenario: "coding-loop/FR-397/S2"
    test "the log and the metrics show the stop", %{dir: dir} do
      f = fixture(dir)
      assert {:ok, _} = stop(f, by: "orchestrator", reason: "worked locally")

      {:ok, log} = Log.text(f.root, f.run)
      assert log =~ ~r/^loop \S+ c: stopped$/m
      assert log =~ ~r/ loop_ended .*by=orchestrator .*outcome=stopped .*reason=worked locally/

      assert Status.report(f.root) =~
               ~r/^  loop #{f.run} c: stopped by orchestrator: worked locally$/m

      assert JSON.encode!(Status.json(f.root, Lagrange.Loop.HostProfile.load!(f.root))) =~
               "worked locally"

      [today, _total] = Status.health_metrics(f.root, 1, DateTime.utc_now())
      assert today["interventions"] >= 1
      assert today["unattended"] == false
    end
  end
end
