defmodule Lagrange.ModelAccess.DelegatedCancellationTest do
  @moduledoc """
  Cancelling a delegated run leaves no process of that run alive
  (015 T038, quickstart Scenario 9, `SC-005`, `FR-010`, `FR-011`).

  ## What this file actually measures

  It measures the **mechanism**, not our wrapper: `MuonTrap.Daemon` plus the
  OS, with no cgroup. `FR-011` says no process survives its run; whether that
  is achievable without a cgroup is a property of the wrapper, so these tests
  pin the real boundary rather than asserting a guarantee it cannot keep:

    - the immediate child is reaped,
    - so is everything left in the child's process group, foreground or
      background, and
    - a descendant that **leaves** the group is not.

  Recording the third as a passing test would be the over-claim this repo
  keeps producing. It is recorded as a **measured limit** instead, and the
  guarantee is what `FR-003` requires: named, not silently absent.

  ## ⚠️ Why a shell's foreground child is tested twice

  MEASURED 2026-11-07, no cgroup, `MuonTrap.Daemon` + `GenServer.stop`, on
  macOS 26 (`/bin/sh` is bash 3.2) and Ubuntu 24.04 (`/bin/sh` is dash
  0.5.12):

      /bin/sleep N                        -> reaped
      sh -c "/bin/sleep N"                -> reaped
      sh -c "/bin/sleep N; :"             -> reaped
      sh -c "/bin/sleep A & /bin/sleep B" -> reaped
      sh -c "setsid-ed A & /bin/sleep B"  -> B reaped, A SURVIVES

  The wrapper used to signal only its child's pid, and on macOS rows 2 and 1
  were the same measurement: bash execs the last command of `sh -c`, so the
  sleep *was* the immediate child. dash forks it, and on Ubuntu the sleep
  survived its cancelled shell. The macOS result never meant "a shell's
  foreground child is reaped"; it meant "bash did not leave one". Row 3 forks
  under both shells, so the claim is measured on every host. The wrapper now
  leads its child into a process group of its own and signals the group
  (`packages/vendor/muontrap/c_src/muontrap.c`, `signal_child/2`).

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

  # Leaves the shell's process group, then becomes `/bin/sleep N`, so the
  # anchored count still finds it. perl because macOS ships no `setsid(1)`.
  @setsid ~S|perl -MPOSIX -e 'POSIX::setsid() > 0 or die "setsid: $!"; exec @ARGV'|

  # The wrapper is a child subreaper on Linux only; macOS keeps the limit.
  @linux match?({:unix, :linux}, :os.type())

  describe "🔒 cancellation reaps the immediate child (FR-010)" do
    @tag subject: "Lagrange.ModelAccess/directly-launched-process-survive-genserver"
    @tag scenario: "model-access/015-FR-011/S1"
    test "a directly-launched process does not survive GenServer.stop" do
      duration = unique_duration()

      {:ok, daemon} = MuonTrap.Daemon.start_link("/bin/sleep", [to_string(duration)], [])
      on_exit(fn -> reap(duration) end)

      assert wait_until(fn -> pids(duration) != [] end),
             "the probe process never started -- this test would pass vacuously"

      :ok = GenServer.stop(daemon)

      assert wait_until(fn -> pids(duration) == [] end),
             "the immediate child survived cancellation. stdin-EOF -> SIGTERM -> SIGKILL " <>
               "(muontrap.c, kill_child_nicely) is the one part of FR-011 that works " <>
               "without cgroups; if this fails, delegated cancellation has no working path at all"
    end
  end

  describe "🔒 cancellation reaps the child's process group (FR-011, R18)" do
    @tag subject: "Lagrange.ModelAccess/limit-background-job-shell-itself"
    test "🔒 the limit is the background job, not the shell itself" do
      # Distinguishes "shells are never reaped" from "a shell's jobs are never
      # reaped". Under bash this child is exec'd, so it is the row below that
      # measures a forked one on every host.
      duration = unique_duration()

      {:ok, daemon} = MuonTrap.Daemon.start_link("/bin/sh", ["-c", "/bin/sleep #{duration}"], [])
      on_exit(fn -> reap(duration) end)

      assert wait_until(fn -> pids(duration) != [] end)

      :ok = GenServer.stop(daemon)

      assert wait_until(fn -> pids(duration) == [] end),
             "a shell's single FOREGROUND child now survives too, so the gap is wider " <>
               "than R18 records -- re-measure before relying on any part of FR-011"
    end

    @tag subject: "Lagrange.ModelAccess/forked-foreground-child-reaped"
    test "🔒 a foreground child the shell forks rather than execs is reaped" do
      # The trailing `:` keeps bash from exec-ing the sleep, so macOS measures
      # what dash does everywhere: the sleep is a grandchild of the wrapper.
      duration = unique_duration()

      {:ok, daemon} =
        MuonTrap.Daemon.start_link("/bin/sh", ["-c", "/bin/sleep #{duration}; :"], [])

      on_exit(fn -> reap(duration) end)

      assert wait_until(fn -> pids(duration) != [] end),
             "the probe process never started -- this test would pass vacuously"

      :ok = GenServer.stop(daemon)

      assert wait_until(fn -> pids(duration) == [] end),
             "a grandchild in the wrapper's child's process group survived " <>
               "cancellation: the wrapper signalled one pid, not the group"
    end

    @tag subject: "Lagrange.ModelAccess/background-job-reaped-with-its-shell"
    test "a background job is reaped with its shell on a host without cgroups" do
      # The inverse of the test this replaced, which asserted the leak and was
      # written to fail the day it stopped leaking. It did, once the wrapper
      # signalled the group; what still leaks is the limit below.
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

      assert wait_until(fn -> pids(duration) == [] and pids(other) == [] end),
             "a background job survived cancellation although it shares its " <>
               "shell's process group: survivors #{inspect(pids(duration) ++ pids(other))}"
    end
  end

  describe "🔒 on Linux the wrapper adopts what leaves the group (FR-011, R18)" do
    @tag subject: "Lagrange.ModelAccess/setsid-descendant-reaped-on-linux"
    @tag scenario: "model-access/015-FR-011/S3"
    @tag skip: if(@linux, do: false, else: "PR_SET_CHILD_SUBREAPER is Linux-only")
    test "a descendant that calls setsid is reaped by the subreaper wrapper" do
      duration = unique_duration()
      escaped = duration + 1

      {:ok, daemon} =
        MuonTrap.Daemon.start_link(
          "/bin/sh",
          ["-c", "#{@setsid} /bin/sleep #{escaped} & /bin/sleep #{duration}"],
          []
        )

      on_exit(fn ->
        reap(duration)
        reap(escaped)
      end)

      assert wait_until(fn -> pids(duration) != [] and pids(escaped) != [] end),
             "the probe processes never started -- this test would pass vacuously"

      :ok = GenServer.stop(daemon)

      assert wait_until(fn -> pids(duration) == [] and pids(escaped) == [] end),
             "a descendant in a session of its own survived cancellation on Linux: " <>
               "the wrapper did not adopt it (muontrap.c, become_subreaper/sweep_adopted)"
    end
  end

  describe "⚠️ MEASURED LIMIT: a descendant that leaves the group is NOT reaped here (FR-011, R18)" do
    @describetag :measured_limit

    @tag subject: "Lagrange.ModelAccess/background-job-survives-cancellation-host"
    @tag scenario: "model-access/015-FR-011/S2"
    @tag skip: if(@linux, do: "Linux reaps it: the test above", else: false)
    test "a descendant that calls setsid survives cancellation on a host without cgroups" do
      # ⚠️ This test asserts the DEFECT, deliberately.
      #
      # `FR-011` requires no process to survive its run. Without a cgroup that
      # does not hold for a process that leaves the group, and a test asserting
      # it does would fail; a test skipped here would leave the gap invisible.
      # So this pins the actual behaviour, and it is written to FAIL THE DAY IT
      # STOPS LEAKING -- at which point the guarantee can be promoted and this
      # test replaced by its inverse.
      duration = unique_duration()
      escaped = duration + 1

      {:ok, daemon} =
        MuonTrap.Daemon.start_link(
          "/bin/sh",
          ["-c", "#{@setsid} /bin/sleep #{escaped} & /bin/sleep #{duration}"],
          []
        )

      on_exit(fn ->
        reap(duration)
        reap(escaped)
      end)

      assert wait_until(fn -> pids(duration) != [] and pids(escaped) != [] end),
             "the probe processes never started -- this test would pass vacuously"

      :ok = GenServer.stop(daemon)

      assert wait_until(fn -> pids(duration) == [] end),
             "the group member survived, so this test no longer isolates the escape"

      # Give the mechanism every chance to reap before declaring a survivor.
      refute wait_until(fn -> pids(escaped) == [] end),
             """
             A descendant in a session of its own is now reaped on this host. That is
             GOOD NEWS and this test is what should change:

               - if `:cgroup_base` was set (Linux), FR-011 is met via cgroup.kill and
                 this test belongs behind an OS guard;
               - if muontrap changed, R14/R18 need re-measuring;

             Either way, promote the guarantee and replace this with its inverse.
             Do NOT delete it -- the guarantee it names is the one FR-011 asks for.
             """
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
