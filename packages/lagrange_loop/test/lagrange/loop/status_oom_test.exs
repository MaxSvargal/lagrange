defmodule Lagrange.Loop.StatusOomTest do
  # protects: coding-loop/FR-322 a run unit or the watch's own unit ended by the OOM killer
  # is recorded once as an oom_killed event with one orchestrator item, and the day that
  # holds it counts it and is not unattended
  # protects: coding-loop/FR-10181 a unit the host killed orphans its loop as a harness stop
  use Lagrange.Loop.Case, async: false

  require Ash.Query

  alias Lagrange.Loop.{Inbox, Status, Watch}
  alias Lagrange.Loop.Store.{Event, Loop}

  defp script!(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
  end

  # A user manager where every run unit has ended with `result`, and a journal that holds
  # `journal` for the watch's own unit and the manager's last line for a run unit.
  defp manager!(dir, result, journal \\ "") do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "own.journal"), journal)

    script!(bin, "systemctl", """
    case "$*" in
      *Version*) echo 255 ;;
      *MemoryPeak*) printf 'MemoryPeak=21873295360\\nMemoryMax=21873295360\\n' ;;
      *MemoryMax*) echo infinity ;;
      *Slice*) echo Slice=lagrange-runs.slice ;;
      *list-units*) ;;
      *ActiveState*) echo failed ;;
      *Result*) printf 'Result=#{result}\\nExecMainStatus=9\\n' ;;
    esac
    """)

    script!(bin, "journalctl", """
    case "$*" in
      *lagrange-loop-product*) cat "#{bin}/own.journal" ;;
      *) echo "Failed with result '#{result}'." ;;
    esac
    """)

    script!(bin, "systemd-run", "exit 0\n")
    bin
  end

  defp unit_loop!(root, change) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: [change], base: "main", kind: "code", owner: System.pid()},
        action: :start
      )

    Ash.update!(loop, %{owner: "lagrange-loop-" <> String.slice(loop.id, 0, 8)}, action: :place)
  end

  defp watch(root, bin) do
    Watch.tick(root,
      base: "main",
      worktrees: Path.join(Path.dirname(root), "worktrees"),
      path: bin <> ":" <> System.get_env("PATH", ""),
      unit: "lagrange-loop-product"
    )
  end

  defp kills(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.read!()
    |> Enum.filter(&(&1.kind == "oom_killed"))
  end

  defp items(root), do: Enum.filter(Inbox.items(root), &(&1.kind == "oom_killed"))

  @tag scenario: "coding-loop/FR-10181/S1"
  test "a run unit the host killed is a harness stop, one that failed otherwise is not", %{
    dir: dir
  } do
    for {result, harness} <- [{"oom-kill", true}, {"exit-code", false}] do
      root = repo!(Path.join(dir, result), %{"draft" => unplanned()})
      unit_loop!(root, "c")

      watch(root, manager!(Path.join(dir, result), result))

      assert [%{data: %{"harness" => ^harness}}] =
               Event
               |> Ash.Query.for_read(:in_repo, %{repo_root: root})
               |> Ash.Query.filter(kind == "orphaned")
               |> Ash.read!()
    end
  end

  @tag scenario: "coding-loop/FR-322/S1"
  test "a run unit's kill shows in the metrics", %{dir: dir} do
    root = repo!(dir, %{"draft" => unplanned()})
    bin = manager!(dir, "oom-kill")
    loop = unit_loop!(root, "c")

    watch(root, bin)
    watch(root, bin)

    assert [%{data: %{"unit" => unit}}] = kills(root)
    assert unit == loop.owner
    assert [item] = items(root)
    assert item.addressee == "orchestrator"
    assert item.reason =~ loop.owner

    LagrangeTestKit.Shell.capture()
    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(["metrics", "--days", "1", "--json"]) end)
    assert_received {:mix_shell, :info, [json]}

    assert [%{"oom_killed" => 1, "unattended" => false}, %{"oom_killed" => 1}] =
             JSON.decode!(json)
  end

  @tag scenario: "coding-loop/FR-322/S3"
  test "units one slice's overrun killed are one item naming slice, peak, limit and units", %{
    dir: dir
  } do
    root = repo!(dir, %{"draft" => unplanned()})
    bin = manager!(dir, "oom-kill")
    loops = for change <- ~w(c d), do: unit_loop!(root, change)

    watch(root, bin)
    watch(root, bin)

    assert length(kills(root)) == 2
    assert [item] = items(root)

    assert item.reason =~
             "lagrange-runs.slice, whose memory peaked at 20860 MB of a limit of 20860 MB"

    for loop <- loops, do: assert(item.reason =~ loop.owner)
  end

  @tag scenario: "coding-loop/FR-322/S1"
  test "a unit that failed otherwise is no kill", %{dir: dir} do
    root = repo!(dir, %{"draft" => unplanned()})
    bin = manager!(dir, "exit-code")
    unit_loop!(root, "c")

    watch(root, bin)

    assert kills(root) == []
    assert items(root) == []
    assert [%{"oom_killed" => 0}, _] = Status.health_metrics(root, 1, DateTime.utc_now())
  end

  @tag scenario: "coding-loop/FR-322/S2"
  test "the watch's own kill is recorded once", %{dir: dir} do
    root = repo!(dir, %{"draft" => unplanned()})

    journal = """
    1731436700.000001 host systemd[900]: Started lagrange-loop-product.service - Lagrange loop.
    1731436740.123456 host systemd[900]: lagrange-loop-product.service: A process of this unit has been killed by the OOM killer.
    1731436740.200000 host systemd[900]: lagrange-loop-product.service: Failed with result 'oom-kill'.
    1731436770.000001 host systemd[900]: Started lagrange-loop-product.service - Lagrange loop.
    """

    bin = manager!(dir, "exit-code", journal)

    watch(root, bin)
    watch(root, bin)

    assert [%{data: %{"unit" => "lagrange-loop-product"}}] = kills(root)
    assert [item] = items(root)
    assert item.reason =~ "lagrange-loop-product"

    assert [%{"oom_killed" => 1, "unattended" => false}, _] =
             Status.health_metrics(root, 1, DateTime.utc_now())
  end
end
