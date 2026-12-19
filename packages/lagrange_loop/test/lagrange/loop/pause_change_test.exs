defmodule Lagrange.Loop.PauseChangeTest do
  # protects: `pause --change NAME` holds one change and stops only the
  # loops that run it, keeping their work and dropping their claims, while
  # every other loop, unit and claim stays as it was; a unit that will not
  # stop keeps the hold; only `resume --change` lifts it.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Claims, Status, Worktree}
  alias Lagrange.Loop.Store.{Hold, Loop}

  # Changes `c` and `d` approved and startable, with a claims remote and a
  # systemctl shim in `bin`.
  defp product(dir) do
    root = repo!(dir, %{"c" => planned(), "d" => planned()})
    remote = Path.join(dir, "shared.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", remote])
    git!(root, ["remote", "add", "server", remote])
    git!(root, ["push", "-q", "server", "main"])
    %{root: root, bin: systemctl!(dir)}
  end

  # A live loop on `change` in its own active unit, with one commit on its
  # branch and the loop host's claim.
  defp live!(f, change) do
    loop =
      Ash.create!(Loop, %{repo_root: f.root, changes: [change], base: "main", kind: "code"},
        action: :start
      )

    run = String.slice(loop.id, 0, 8)
    unit = "lagrange-loop-" <> run
    worktree = Path.join([Path.dirname(f.root), "worktrees", run])
    branch = Worktree.branch(change, run)
    git!(f.root, ["worktree", "add", "-q", "-b", branch, worktree, "main"])
    write!(worktree, "lib/#{change}.ex", change)
    git!(worktree, ["add", "-A"])
    git!(worktree, ["commit", "-q", "-m", "#{change}: lib/#{change}.ex"])
    loop = Ash.update!(loop, %{worktree: worktree, owner: unit}, action: :place)
    File.write!(Path.join([f.bin, "units", unit]), "active\n")
    assert Claims.claim(f.root, change, Claims.loop(f.root)) == :ok
    %{loop: loop, run: run, unit: unit, worktree: worktree, branch: branch}
  end

  defp systemctl!(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(Path.join(bin, "units"))
    path = Path.join(bin, "systemctl")

    File.write!(path, """
    #!/bin/sh
    for u; do :; done
    case "$*" in
      *ActiveState*) cat #{bin}/units/$u 2>/dev/null || echo inactive ;;
      *" stop "*) echo "stop $u" >> #{bin}/stops; [ -e #{bin}/stuck ] || echo inactive > #{bin}/units/$u ;;
    esac
    """)

    File.chmod!(path, 0o755)
    bin
  end

  defp unit_state(f, l),
    do: f.bin |> Path.join("units/#{l.unit}") |> File.read!() |> String.trim()

  defp mix_loop(f, args) do
    LagrangeTestKit.Env.with_env(%{"PATH" => f.bin <> ":" <> System.get_env("PATH", "")})
    LagrangeTestKit.Shell.capture()
    File.cd!(f.root, fn -> Mix.Tasks.Lagrange.Loop.run(args) end)
  end

  defp change_holds(root, change) do
    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.read!()
    |> Enum.filter(&(&1.repo_root == root and &1.target == "change:" <> change))
  end

  defp starts(decision), do: List.flatten(decision.start)

  describe "coding-loop/FR-436" do
    @tag scenario: "coding-loop/FR-436/S1"
    test "one change is held and stopped, another keeps running", %{dir: dir} do
      f = product(dir)
      c = live!(f, "c")
      d = live!(f, "d")
      tip = git!(f.root, ["rev-parse", c.branch])
      d_claim = Claims.read(f.root)["d"]

      mix_loop(f, [
        "pause",
        "--change",
        "c",
        "--by",
        "orchestrator",
        "--reason",
        "worked locally",
        "--lift",
        "the lane lands"
      ])

      assert unit_state(f, c) == "inactive"
      assert Ash.get!(Loop, c.loop.id).outcome == :stopped
      assert git!(f.root, ["rev-parse", c.branch]) == tip
      assert File.dir?(c.worktree)
      refute Map.has_key?(Claims.read(f.root), "c")

      assert unit_state(f, d) == "active"
      assert Ash.get!(Loop, d.loop.id).outcome == nil
      assert Claims.read(f.root)["d"] == d_claim

      assert [hold] = change_holds(f.root, "c")
      assert hold.by == "orchestrator"

      assert Status.report(f.root) =~
               "  change:c: set by orchestrator: paused: worked locally; lifts when the lane lands"
    end

    @tag scenario: "coding-loop/FR-436/S2"
    test "a held change with no loop is not started and resume --change hands it back",
         %{dir: dir} do
      f = product(dir)

      mix_loop(f, ["pause", "--change", "c"])
      first = starts(tick(f.root))

      assert "d" in first
      refute "c" in first

      mix_loop(f, ["resume", "--change", "c"])
      assert "c" in starts(tick(f.root))
    end

    @tag scenario: "coding-loop/FR-436/S3"
    test "a unit that will not stop keeps the hold", %{dir: dir} do
      f = product(dir)
      c = live!(f, "c")
      File.write!(Path.join(f.bin, "stuck"), "")

      assert {:error, text} =
               Lagrange.Loop.Stop.pause_change(f.root, "c", path: f.bin, timeout: 300)

      assert text =~ c.unit
      assert [_] = change_holds(f.root, "c")
      assert Ash.get!(Loop, c.loop.id).outcome == nil
      assert Claims.read(f.root)["c"] =~ Claims.loop(f.root)
    end

    @tag scenario: "coding-loop/FR-436/S4"
    test "the generic resume leaves a change hold", %{dir: dir} do
      f = product(dir)

      mix_loop(f, ["pause", "--change", "c"])
      mix_loop(f, ["resume"])

      assert [_] = change_holds(f.root, "c")
    end
  end
end
