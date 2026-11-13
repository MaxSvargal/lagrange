defmodule Lagrange.ModelAccess.WrapperSignalTest do
  @moduledoc """
  The launch wrapper never signals pid -1 or 0. `kill(-1, sig)` ends every
  process of the user and `kill(0, sig)` the whole process group; a failed
  `fork()` returns -1 and fed `kill_child_nicely/1` exactly that. The harness
  compiles the vendored `muontrap.c` with `kill` and `fork` replaced, so
  nothing is signalled even when a check is gone.
  """
  use ExUnit.Case, async: true

  @harness Path.expand("../../fixtures/wrapper/signal.c", __DIR__)

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    binary = Path.join(dir, "signal")
    c_src = Path.join(Mix.Project.deps_paths().muontrap, "c_src")

    assert {_, 0} =
             System.cmd(
               "cc",
               ~w(-O2 -std=c99 -D_GNU_SOURCE -w -I #{c_src} -o #{binary} #{@harness}),
               stderr_to_stdout: true
             )

    {:ok, binary: binary}
  end

  # guards: unstated -- the launch wrapper never passes pid 0 or -1 to kill, so a failed fork cannot signal every process of the user
  @tag subject: "Lagrange.ModelAccess.Cli.Launch/kill-child-nicely-skips-pid-0-and-minus-1"
  test "kill_child_nicely returns before kill for pid -1 and 0", %{binary: binary} do
    assert System.cmd(binary, ["kill"], stderr_to_stdout: true) ==
             {"kill calls 0 bad target 0", 0}
  end

  # guards: unstated -- the wrapper signals its child's process group only when the child leads one, never pid 0 or -1
  @tag subject: "Lagrange.ModelAccess.Cli.Launch/group-signal-targets-only-a-led-group"
  test "the group signal targets only a group the child leads", %{binary: binary} do
    # pgid 0 and 1 fall back to the child's own pid; 42 is signalled as -42,
    # and the sweep after it probes and then kills the same group.
    assert System.cmd(binary, ["group"], stderr_to_stdout: true) ==
             {"targets 42 42 -42 -42 -42", 0}
  end

  # guards: unstated -- the launch wrapper stops when fork fails and never carries -1 on as the child pid
  @tag subject: "Lagrange.ModelAccess.Cli.Launch/fork-exec-stops-when-fork-fails"
  test "fork_exec stops when fork fails", %{binary: binary} do
    assert {out, status} = System.cmd(binary, ["fork"], stderr_to_stdout: true)
    assert status != 0
    assert out =~ "MUONTRAP: fork"
    refute out =~ "returned"
  end

  # guards: unstated -- both vendored muontrap checks that stop a signal to pid -1 stay in the source
  @tag subject: "Lagrange.ModelAccess.Cli.Launch/vendored-source-keeps-both-checks"
  test "the vendored source keeps both checks" do
    src = File.read!(Path.join([Mix.Project.deps_paths().muontrap, "c_src", "muontrap.c"]))

    assert src =~ ~r/pid_t pid = fork\(\);\s*if \(pid < 0\)\s*FATAL\(/

    assert src =~
             ~r/static void kill_child_nicely\(pid_t child\)\s*\{[^}]*?if \(child <= 0\)\s*return;/s
  end
end
