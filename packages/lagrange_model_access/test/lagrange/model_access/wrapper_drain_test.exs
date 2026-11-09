defmodule Lagrange.ModelAccess.WrapperDrainTest do
  @moduledoc "The launch wrapper forwards a child's last output whatever the monotonic clock reads."
  use ExUnit.Case, async: true

  @harness Path.expand("../../fixtures/wrapper/drain.c", __DIR__)

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "Lagrange.ModelAccess.Cli.Launch/wrapper-drains-output-near-clock-wrap"
  test "output left in the pipe at exit is drained five seconds before the clock passes INT_MAX microseconds",
       %{tmp_dir: dir} do
    binary = Path.join(dir, "drain")
    c_src = Path.join(Mix.Project.deps_paths().muontrap, "c_src")

    assert {_, 0} =
             System.cmd(
               "cc",
               ~w(-O2 -std=c99 -D_GNU_SOURCE -w -I #{c_src} -o #{binary} #{@harness}),
               stderr_to_stdout: true
             )

    assert System.cmd(binary, [], stderr_to_stdout: true) == {"forwarded 4 bytes", 0}
  end
end
