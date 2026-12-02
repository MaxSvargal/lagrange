defmodule Gatehouse.LanesCeilingReportTest do
  @moduledoc """
  A lane that a VM ceiling halt ends reports the ceiling and the binary its
  log names, and any other 137 keeps `FAILED (137)` (`verification/FR-1585`).
  """
  use ExUnit.Case, async: true
  # protects: verification/FR-1585, a VM ceiling halt reads as the tree's red, not the host's

  alias Gatehouse.Tests.Lanes

  @moduletag timeout: 300_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Table do
    def base_lanes, do: []
    def split(_name), do: :single
  end

  # A `mix` whose lane run prints the ceiling halt and exits 137 for
  # `HALT=ceiling`, or kills itself with SIGKILL for `HALT=kill`.
  @mix """
  #!/bin/sh
  case "$1" in compile) exit 0 ;; esac
  echo "Running ExUnit with seed: 1, max_cases: 1"
  case "$HALT" in
    ceiling)
      echo "gatehouse: this VM holds 13900 MB, over its ceiling of 8192 MB (GATEHOUSE_VM_CEILING); halting \\`test\\` in /w" >&2
      echo "  processes 900 MB, binary 12698 MB, ets 40 MB" >&2
      echo "  largest: #PID<0.1.0> 300 MB :runaway" >&2
      echo "  held binary: #PID<0.1.0> 12000 MB :runaway; top five reference 94% of binary" >&2
      exit 137
      ;;
    kill) kill -9 $$ ;;
  esac
  exit 1
  """

  setup %{tmp_dir: tmp} do
    root = Path.join(tmp, "proj")
    File.mkdir_p!(Path.join(root, "a"))
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    bin = Path.join(tmp, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), @mix)
    File.chmod!(Path.join(bin, "mix"), 0o755)
    Gatehouse.Config.put_scoped(:heavy_port, Gatehouse.Ports.heavy_port())
    pool = Lanes.slot_pool(units: 2, free: fn -> nil end)
    on_exit(fn -> Process.exit(pool, :kill) end)
    %{root: root, bin: bin, pool: pool}
  end

  defp run(%{root: root, pool: pool, bin: bin}, halt) do
    env = [{"PATH", bin <> ":" <> System.get_env("PATH")}, {"HALT", halt}]

    assert_raise Mix.Error, fn ->
      Lanes.run(
        [{"a", "a", ["test/one_test.exs"], env}],
        nil,
        root: root,
        table: Table,
        slots: pool,
        compile: false,
        alone_reruns: 0,
        metered: false
      )
    end

    shell_lines()
  end

  defp shell_lines do
    receive do
      {:mix_shell, _kind, [line]} -> [line | shell_lines()]
    after
      0 -> []
    end
  end

  @tag scenario: "verification/FR-1585/S1"
  test "a ceiling halt is named in the lane line", context do
    lines = run(context, "ceiling")
    report = Enum.join(lines, "\n")

    assert Enum.any?(
             lines,
             &(&1 =~
                 ~r/^  a FAILED \(vm ceiling 8192 MB, binary 12698 MB\), full log at \S+a\.log\n?$/)
           ),
           report

    refute report =~ "FAILED (137)", report
  end

  @tag scenario: "verification/FR-1585/S2"
  test "another kill keeps 137", context do
    lines = run(context, "kill")
    report = Enum.join(lines, "\n")

    assert Enum.any?(lines, &(&1 =~ ~r/^  a FAILED \(137\), full log at \S+a\.log\n?$/)), report
    refute report =~ "vm ceiling", report
  end
end
