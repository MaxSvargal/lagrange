defmodule Lagrange.ModelAccess.DelegatedCancellationTest do
  @moduledoc """
  Cancelling a delegated run leaves no process of that run alive
  (015 T038, quickstart Scenario 9, `SC-005`, `FR-010`, `FR-011`).

  ## What this file actually measures

  It measures the **mechanism**, not our wrapper. `FR-011` says no process
  survives its run; whether that is achievable on this host is a property of
  `muontrap` plus the OS, and it is not currently achievable here. So these
  tests pin the real boundary rather than asserting a guarantee the platform
  cannot keep:

    - the immediate child is reaped (it is, reliably), and
    - a **backgrounded** child is not (it is not, on macOS without cgroups).

  Recording the second as a passing test would be the over-claim this repo
  keeps producing. It is recorded as a **measured limit** instead, and the
  guarantee is what `FR-003` requires: named, not silently absent.

  ## ⚠️ Why every process here is backgrounded

  MEASURED (R18): under `MuonTrap.Daemon` + `GenServer.stop` on macOS,

      /bin/sleep N                        -> reaped
      sh -c "exec /bin/sleep N"           -> reaped
      sh -c "/bin/sleep N"                -> reaped
      sh -c "/bin/sleep A & /bin/sleep B" -> BOTH SURVIVE
      sh -c "/bin/sleep A & wait"         -> A SURVIVES

  A test that launches a single foreground child therefore **passes against a
  mechanism that leaks every background job**. Since an agent CLI backgrounds
  its tool subprocesses, that shape is the one that matters, and the first
  three rows are worthless as evidence. `reaps_immediate_child` below exists
  only to keep the two halves distinguishable -- so a future regression in the
  part that *does* work cannot hide inside the part that does not.

  ## Counting

  `pgrep -f '^/bin/sleep <duration>$'` -- an exact whole-command match against a
  per-test unique duration. An earlier probe counted with `ps | grep <tag>` and
  reported 3 processes where 1 existed, because the pattern matched
  `muontrap`'s own argv and the `grep` itself. Anchored matching is not
  fastidiousness here: a loose pattern is what makes a leak test report a leak
  that is not there, or miss one that is.
  """
  use ExUnit.Case, async: true

  alias Lagrange.ModelAccess.TestSupport.Eventually

  @moduletag :delegated_cli

  # Generous: these must outlive the test so a survivor is detectable, but be
  # cleaned up unconditionally in `on_exit` so a failure cannot leak a process
  # into the developer's machine for an hour.
  @sleep_seconds 3600

  describe "🔒 cancellation reaps the immediate child (FR-010)" do
    @tag subject: "Lagrange.ModelAccess/directly-launched-process-survive-genserver"
    test "a directly-launched process does not survive GenServer.stop" do
      duration = unique_duration()

      {:ok, daemon} = MuonTrap.Daemon.start_link("/bin/sleep", [to_string(duration)], [])
      on_exit(fn -> reap(duration) end)

      assert wait_until(fn -> pids(duration) != [] end),
             "the probe process never started -- this test would pass vacuously"

      :ok = GenServer.stop(daemon)

      assert wait_until(fn -> pids(duration) == [] end),
             "the immediate child survived cancellation. stdin-EOF -> SIGTERM -> SIGKILL " <>
               "(muontrap.c:864-868) is the one part of FR-011 that works without cgroups; " <>
               "if this fails, delegated cancellation has no working path at all"
    end
  end

  describe "⚠️ MEASURED LIMIT: a backgrounded child is NOT reaped here (FR-011, R18)" do
    @describetag :measured_limit

    @tag subject: "Lagrange.ModelAccess/background-job-survives-cancellation-host"
    test "a background job survives cancellation on a host without cgroups" do
      # ⚠️ This test asserts the DEFECT, deliberately.
      #
      # `FR-011` requires no process to survive its run. That does not hold on
      # this host, and a test asserting it does would fail; a test skipped on
      # macOS would leave the gap invisible. So this pins the actual behaviour,
      # and it is written to FAIL THE DAY IT STOPS LEAKING -- at which point
      # the guarantee can be promoted and this test replaced by its inverse.
      duration = unique_duration()
      other = duration + 1

      {:ok, daemon} =
        MuonTrap.Daemon.start_link(
          "/bin/sh",
          ["-c", "/bin/sleep #{other} & /bin/sleep #{duration}"],
          []
        )

      on_exit(fn ->
        reap(duration)
        reap(other)
      end)

      assert wait_until(fn -> pids(duration) != [] and pids(other) != [] end),
             "the probe processes never started -- this test would pass vacuously"

      :ok = GenServer.stop(daemon)

      # Give the mechanism every chance to reap before declaring a survivor.
      refute wait_until(fn -> pids(duration) == [] and pids(other) == [] end),
             """
             Background jobs are now reaped on this host. That is GOOD NEWS and this
             test is what should change:

               - if `:cgroup_base` was set (Linux), FR-011 is met via cgroup.kill and
                 this test belongs behind an OS guard;
               - if muontrap changed, R14/R18 need re-measuring;

             Either way, promote the guarantee and replace this with its inverse.
             Do NOT delete it -- the guarantee it names is the one FR-011 asks for.
             """

      survivors = pids(duration) ++ pids(other)

      assert survivors != [],
             "inconsistent: wait_until reported a leak but no survivors are listed"
    end

    @tag subject: "Lagrange.ModelAccess/limit-background-job-shell-itself"
    test "🔒 the limit is the background job, not the shell itself" do
      # Distinguishes "shells are never reaped" from "a shell's jobs are never
      # reaped". Without this, the test above could be satisfied by a much
      # broader (and differently-fixed) defect.
      duration = unique_duration()

      {:ok, daemon} = MuonTrap.Daemon.start_link("/bin/sh", ["-c", "/bin/sleep #{duration}"], [])
      on_exit(fn -> reap(duration) end)

      assert wait_until(fn -> pids(duration) != [] end)

      :ok = GenServer.stop(daemon)

      assert wait_until(fn -> pids(duration) == [] end),
             "a shell's single FOREGROUND child now survives too, so the gap is wider " <>
               "than R18 records -- re-measure before relying on any part of FR-011"
    end
  end

  # ── helpers ───────────────────────────────────────────────────────────────

  # Exact whole-command match. See the moduledoc on why this is anchored.
  defp pids(duration) do
    {out, _} = System.cmd("sh", ["-c", "pgrep -f '^/bin/sleep #{duration}$' || true"])
    String.split(out, "\n", trim: true)
  end

  defp reap(duration) do
    System.cmd("sh", ["-c", "pkill -f '^/bin/sleep #{duration}$' || true"])
    :ok
  end

  # Polls instead of sleeping a fixed interval: a fixed sleep either makes the
  # suite slow or makes it flaky, and here a false "reaped" reading is exactly
  # the wrong answer to get intermittently.
  # Unique per test so concurrent runs and leftover processes from a previous
  # failed run cannot be miscounted as this run's survivors.
  defp unique_duration, do: @sleep_seconds + System.unique_integer([:positive])

  defp wait_until(fun, timeout_ms \\ 4_000, interval_ms \\ 100),
    do: Eventually.holds?(fun, timeout: timeout_ms, interval: interval_ms)
end
