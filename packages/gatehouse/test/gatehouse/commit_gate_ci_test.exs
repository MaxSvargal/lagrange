defmodule Gatehouse.CommitGateCiTest do
  # protects: testing/FR-1456, the commit gate runs on a check host first: the host's green
  # passes the commit with no local step, its red refuses it, and an unreachable host leaves
  # the gate local
  # guards: Gatehouse.CommitGate.run/3
  # `Remote.start/4` packs the tree under `File.cd!/2`, which is global to the VM.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Gatehouse.{CommitGate, Config, Verdicts}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gib 1024 * 1024 * 1024

  defmodule Gate do
    @moduledoc false
    # One precommit step that leaves a mark in the checkout each time it runs.
    def steps(:precommit) do
      [
        %Gatehouse.Step{
          name: "mark",
          after: [],
          run: fn _ ->
            File.write!(Path.join(Gatehouse.Config.root(), "ran.mark"), "ran\n", [:append])
            :ok
          end,
          fix: {:edit, "x"}
        }
      ]
    end

    def steps(_gate), do: []
  end

  # The check host's `ssh`: prints `reply` and exits as `exit` says.
  @ssh ~S"""
  #!/bin/sh
  cat > /dev/null
  cat "$STUB_DIR/reply" 2>/dev/null
  exit "$(cat "$STUB_DIR/exit" 2>/dev/null || echo 0)"
  """

  defp git(args, cd) do
    {out, 0} =
      System.cmd("git", args,
        cd: cd,
        stderr_to_stdout: true,
        env: [
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"},
          {"GIT_AUTHOR_NAME", "t"},
          {"GIT_AUTHOR_EMAIL", "t@t"},
          {"GIT_COMMITTER_NAME", "t"},
          {"GIT_COMMITTER_EMAIL", "t@t"}
        ]
      )

    String.trim(out)
  end

  setup %{tmp_dir: dir} do
    mirror = Path.join(dir, "mirror.git")
    lane = Path.join(dir, "lane")
    stub = Path.join(dir, "stub")
    bin = Path.join(dir, "bin")
    git(~w(init -q --bare --initial-branch=main #{mirror}), dir)
    git(~w(init -q --initial-branch=main #{lane}), dir)

    File.write!(Path.join(lane, ".gatehouse.exs"), """
    [
      base: "main",
      gates: #{inspect(Gate)},
      handback: [host: "loop@host", path: "/home/loop/demo", remote: "server"],
      ci: [first: true, seats: [check: [host: "gate@check"]], busy_s: 0, retry_s: 0]
    ]
    """)

    File.write!(Path.join(lane, ".gitignore"), "_build/\nran.mark\n")
    git(~w(add .gatehouse.exs .gitignore), lane)
    git(~w(commit -q -m base), lane)
    git(["remote", "add", "server", mirror], lane)
    git(~w(push -q server main), lane)
    File.write!(Path.join(lane, "edit.txt"), "the lane's edit\n")
    git(~w(add edit.txt), lane)

    File.mkdir_p!(stub)
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "ssh"), @ssh)
    File.chmod!(Path.join(bin, "ssh"), 0o755)

    Config.put_scoped(:root, lane)
    Config.put_scoped(:heavy_port, Gatehouse.Ports.heavy_port())
    Config.put_scoped(:disk_floor_env, :unset)
    Config.put_scoped(:docker_free_bytes, {:ok, 100 * @gib})

    Config.put_scoped(:env, %{
      "PATH" => bin <> ":" <> System.get_env("PATH"),
      "GATEHOUSE_LOCAL_ONLY" => nil,
      "GATEHOUSE_HEAVY_SEATS" => Path.join(dir, "no-seats.exs"),
      "STUB_DIR" => stub
    })

    %{lane: lane, stub: stub, tree: git(~w(write-tree), lane)}
  end

  defp answer(stub, text, status) do
    File.write!(Path.join(stub, "reply"), text)
    File.write!(Path.join(stub, "exit"), "#{status}\n")
  end

  defp started(tree, status) do
    """
    lane-gate: seat 1 of demo runs tree #{tree} in lagrange-runs.slice as lagrange-lane-gate-demo-1
    lane-gate: run R1 of demo, gate precommit, tree #{tree}, exit #{status}
    """
  end

  # What the gate said through the Mix shell and on stdout.
  defp judge(lane, tree) do
    out =
      capture_io(fn ->
        CommitGate.run(tree, Config.read(lane), all: true, free: 40 * @gib)
      end)

    said = collect([])
    Enum.join(said, "\n") <> "\n" <> out
  end

  defp collect(lines) do
    receive do
      {:mix_shell, _kind, [line]} -> collect([line | lines])
    after
      0 -> Enum.reverse(lines)
    end
  end

  defp marked?(lane), do: File.exists?(Path.join(lane, "ran.mark"))

  describe "testing/FR-1456/S1" do
    @describetag scenario: "testing/FR-1456/S1"

    test "a green host run passes the commit without a local step", %{
      lane: lane,
      stub: stub,
      tree: tree
    } do
      answer(stub, started(tree, 0), 0)

      out = judge(lane, tree)

      assert out =~ "precommit: passed on check for tree #{String.slice(tree, 0, 12)}", out
      refute marked?(lane)
      assert %{"status" => "ok", "seat" => "check"} = Verdicts.fetch(lane, tree, "precommit")
    end
  end

  describe "testing/FR-1456/S2" do
    @describetag scenario: "testing/FR-1456/S2"

    test "a red host run refuses the commit and records its red", %{
      lane: lane,
      stub: stub,
      tree: tree
    } do
      answer(stub, started(tree, 1), 1)

      assert_raise Mix.Error, ~r/red on check/, fn -> judge(lane, tree) end

      refute marked?(lane)

      assert %{"status" => "failed", "seat" => "check", "failed" => [%{"step" => "precommit"}]} =
               Verdicts.fetch(lane, tree, "precommit")
    end
  end

  describe "testing/FR-1456/S3" do
    @describetag scenario: "testing/FR-1456/S3"

    test "an unreachable host leaves the gate local", %{lane: lane, stub: stub, tree: tree} do
      answer(stub, "ssh: connect to host check port 22: Connection refused\n", 255)

      out = judge(lane, tree)

      assert out =~ ~r/precommit: no check host ran tree \S+ \(check: .*exit 255/, out
      assert marked?(lane)
      verdict = Verdicts.fetch(lane, tree, "precommit")
      assert %{"status" => "ok"} = verdict
      refute Map.has_key?(verdict, "seat")
    end

    test "under GATEHOUSE_LOCAL_ONLY the gate stays local and asks no host", %{
      lane: lane,
      stub: stub,
      tree: tree
    } do
      answer(stub, started(tree, 0), 0)
      Config.put_scoped(:env, Map.put(Config.override(:env), "GATEHOUSE_LOCAL_ONLY", "1"))

      out = judge(lane, tree)

      refute out =~ "check host", out
      assert marked?(lane)
    end
  end
end
