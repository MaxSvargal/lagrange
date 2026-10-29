defmodule Lagrange.ModelAccess.InvocationSize.AnArgumentListFailureIsNamedTest do
  @moduledoc """
  `{#model-access/FR-017/S2}` — a launch that failed with the host's
  argument-list-too-long condition is reported as an oversized invocation, and
  not as a producer that produced no terminal event.

  ⚠️ `@moduletag`, not `@tag`: under `--only scenario:<id>` an untagged test in
  a selected file does not run, and a file executing zero tests is exit 3
  rather than a pass.

  A pure function over an exit status and the child's own output, both of which
  the driver already collects — so this needs nothing from the real binary, and
  `:integration_cli` stays out of `requires:`.

  Sliced out of `Lagrange.ModelAccess.HarnessFailureTest` on 2026-09-12.
  """
  use ExUnit.Case, async: true

  @tag subject: "Lagrange.ModelAccess.Cli.Events/exit-7-nothing-written-oversized"
  test "exit 7 with nothing written is an oversized invocation, not a silent harness" do
    # MEASURED 2026-09-03, Studio session 01a0676d-6c8f-75fb-8b66-1e3272e5ec62:
    # the `:designer` variant carried `exit_status: 7` and was reported as
    # `:no_terminal_event` with `bytes: 0, tail: ""`.
    assert {:invocation_too_large, detail} =
             Lagrange.ModelAccess.Cli.Events.harness_failure(7, "")

    # ⚠️ The remedy has to point at the invocation rather than at the agent. The
    # whole value of this name over the residue is that the residue sends the
    # reader to look at a child that never ran.
    assert detail.remedy =~ "E2BIG"
    assert detail.remedy =~ "too large"
    assert detail.remedy =~ "never started"

    # A nil tail is the same failure: nothing was written either way.
    assert {:invocation_too_large, _detail} =
             Lagrange.ModelAccess.Cli.Events.harness_failure(7, nil)
  end

  @tag subject: "Lagrange.ModelAccess.Cli.Events/child-exited-7-after-writing"
  test "a child that exited 7 AFTER writing bytes is NOT this failure" do
    # ⚠️ The assertion that fails if the clause is written on the status alone.
    # 7 is an ordinary exit code a child is free to choose, and a child that
    # produced output demonstrably started -- so `execve` did not refuse it, and
    # naming this `:invocation_too_large` would send an operator to shrink a
    # prompt that was never the problem.
    assert :unnamed =
             Lagrange.ModelAccess.Cli.Events.harness_failure(
               7,
               ~s({"type":"result","subtype":"error"})
             )
  end
end
