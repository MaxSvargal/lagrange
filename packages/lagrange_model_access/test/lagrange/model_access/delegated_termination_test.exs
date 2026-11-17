defmodule Lagrange.ModelAccess.DelegatedTerminationTest do
  @moduledoc """
  Cancellation and cgroup scoping on the **shipping** launch path.

  ## Why this file exists alongside `delegated_cancellation_test.exs`

  T038's file measures `MuonTrap.Daemon` + `GenServer.stop`. T041 and T044
  replaced that path: this backend opens the wrapper with `Port.open/2` and
  cancels with `Cli.Launch.terminate/2`. So T038's tests now measure a
  mechanism **this module no longer uses** -- they remain valid as a record of
  what the library does, but they would keep passing if `terminate/2` were
  deleted outright.

  That is the over-claiming shape this repo keeps producing, so the shipping
  path gets its own coverage here rather than inheriting a green result it did
  not earn.
  """

  use ExUnit.Case, async: true
  # guards: unstated -- delegated termination is judged by visible behaviour, never mechanism
  use Lagrange.ModelAccess.TestSupport.DelegatedCliCase

  alias Lagrange.ModelAccess.Backend
  alias Lagrange.ModelAccess.Cli.Launch
  alias Lagrange.ModelAccess.TestSupport.Eventually

  @sleep_seconds 300

  describe "terminate/2 (T043) (015-FR-011)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Launch/running-child-reaped"
    test "a running child is reaped", ctx do
      duration = unique_duration()
      on_exit(fn -> reap(duration) end)

      port = launch(duration, ctx)

      assert wait_until(fn -> pids(duration) != [] end),
             "the probe process never started -- this test would pass vacuously"

      assert :ok = Launch.terminate(port)

      assert wait_until(fn -> pids(duration) == [] end),
             "the child survived terminate/2, so FR-010's cancellation does nothing"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Launch/termination-goes-through-wrapper-bare"
    test "🔒 termination goes through the wrapper, not a bare Port.close", ctx do
      # Pins the indirection FR-011 rests on. Without this, `terminate/2` could
      # be reimplemented as a plain `Port.close/1` on a directly-spawned CLI and
      # every other test here would still pass -- while the cgroup scope, the
      # SIGTERM->SIGKILL escalation and the stdin-EOF watch all silently vanish.
      duration = unique_duration()
      on_exit(fn -> reap(duration) end)

      port = launch(duration, ctx)
      on_exit(fn -> Launch.terminate(port) end)

      assert {:name, name} = Port.info(port, :name)

      assert to_string(name) == Launch.wrapper_path(),
             "the launched executable must be the muontrap wrapper; " <>
               "launching the CLI directly gives up orphan prevention entirely"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Launch/terminating-already-closed-port-ok"
    test "terminating an already-closed port is :ok, not a raise", ctx do
      # Idempotency, per 003's rule: an already-dead child is the state we
      # wanted. A cancellation path that raises on a race is a cancellation
      # path that leaves runs stuck.
      duration = unique_duration()
      on_exit(fn -> reap(duration) end)

      port = launch(duration, ctx)
      assert :ok = Launch.terminate(port)
      assert :ok = Launch.terminate(port)
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Launch/terminate-2-returns-rather-blocking"
    test "🔒 terminate/2 returns rather than blocking on a wedged child", ctx do
      # FR-010's requirement is a bounded cancellation. A child that ignores
      # SIGTERM must not hold the caller: that is precisely the run that must
      # not be able to occupy capacity forever.
      duration = unique_duration()
      on_exit(fn -> reap(duration) end)

      # The child ignores SIGTERM, and an ignored signal stays ignored across
      # `exec`, so only SIGKILL ends it. A terminate/2 that blocks on it ends
      # this test at its timeout.
      port = launch_wedged(duration, ctx)

      assert wait_until(fn -> pids(duration) != [] end),
             "the wedged child never started -- this test would pass vacuously"

      assert :ok = Launch.terminate(port, 1_000)

      assert wait_until(fn -> pids(duration) == [] end, 30_000),
             "the child that ignores SIGTERM survived terminate/2: nothing escalated to SIGKILL"
    end
  end

  describe "cgroup scoping (T042) (015-FR-011)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Launch/group-flag-emitted-exactly-host"
    test "the --group flag is emitted exactly when a cgroup base is usable", ctx do
      args =
        Launch.port_options("/bin/echo", ["hi"], with_storage([], ctx))
        |> Keyword.fetch!(:args)

      # ⚠️ Asserted as an equivalence, not as a fixed expectation for this host.
      # Hard-coding "no --group" would make this test a macOS-only assertion
      # that silently stops meaning anything on the Linux host where FR-011 is
      # actually enforceable -- which is the one place it matters.
      assert "--group" in args == (Launch.cgroup_base() != nil),
             "--group must be present iff the host delegates cgroup controllers; " <>
               "without it `cleanup_all_children()` is skipped (muontrap.c:1174-1177)"
    end

    # ⚠️ Added because the assertion above was NOT enough, and the gap it left
    # shipped.
    #
    # Emitting `--group` without `--controller` is a configuration the wrapper
    # REJECTS at exec: "Specify a cgroup controller (-c) if you specify a
    # group_path". Every delegated launch on a cgroups host died on it, while
    # the flag-presence test above passed on every platform -- because it asks
    # whether the mechanism was invoked rather than what happened when it was,
    # the exact shape the observe-the-outcome rule forbids.
    #
    # This test launches. On macOS it launches unconfined-by-cgroups and still
    # proves the option set is valid; on Linux it proves the combination the
    # wrapper actually accepts.
    @tag subject: "Lagrange.ModelAccess.Cli.Launch/launch-carrying-cgroup-options-actually"
    test "a launch carrying the cgroup options actually runs", ctx do
      opts = Launch.port_options("/bin/echo", ["cgroup-ok"], with_storage([], ctx))
      port = Port.open({:spawn_executable, Launch.wrapper_path()}, opts)

      # ⚠️ Waits for OUTPUT, not for `:exit_status`. MEASURED: this launch
      # delivers `{:data, "cgroup-ok\n"}` and then no exit message within 4s,
      # so collecting until exit times out on a launch that plainly worked.
      # Output arriving is the evidence this test wants -- a wrapper that
      # rejected its own flags produces none.
      output =
        receive do
          {^port, {:data, data}} -> IO.iodata_to_binary(data)
        after
          10_000 -> ""
        end

      assert output =~ "cgroup-ok",
             """
             A launch carrying this host's cgroup options produced no output.

             Emitting `--group` with no `--controller` is rejected by the
             wrapper at exec, so the launch dies before the child runs. Asserting
             on flag presence alone does not catch it.

             Got: #{inspect(output)}
             """
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Launch/cgroup-availability-probed-inferred-os"
    test "cgroup availability is probed, not inferred from the OS name" do
      # A Linux host without cgroup v2 mounted has the same gap as macOS.
      # Reporting by kernel name would claim an enforcement the host cannot
      # deliver -- so the probe must be the filesystem one the sandbox
      # mechanisms already use, and this pins that they agree.
      assert Launch.cgroups_available?() ==
               ExSandbox.Capability.check(:resource_limits).available?
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Launch/launch-succeeds-host-without-cgroups"
    test "a launch succeeds on a host without cgroups", ctx do
      # Regression guard, MEASURED: `cgroup_base: nil` raises
      # `ArgumentError: invalid option :cgroup_base with value nil`. Passing the
      # key through as nil would not degrade to "no cgroup" -- it would crash
      # every launch on this host.
      duration = unique_duration()
      on_exit(fn -> reap(duration) end)

      port = launch(duration, ctx)
      on_exit(fn -> Launch.terminate(port) end)

      assert is_port(port)
    end
  end

  describe "the FR-011 gap is recorded, not assumed (T042, FR-014) (015-FR-011)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Launch/cancellation-reported-unmet-exactly-host"
    test "cancellation is reported unmet exactly when the host cannot reap descendants" do
      unmet = Launch.unmet_guarantees()
      names = Enum.map(unmet, fn {name, _} -> name end)

      if Launch.cgroups_available?() do
        refute :cancellation in names,
               "a cgroup host does provide tree teardown; reporting it unmet " <>
                 "under-reports a guarantee that genuinely holds"
      else
        assert :cancellation in names, """
        The static table declares :cancellation provided ("SIGTERM then tree
        teardown"). MEASURED on a host without cgroups, tree teardown does not
        happen -- a child that left the process group survives. Recording it
        as provided is exactly the indistinguishability FR-014 forbids: the
        run's record would assert a teardown that did not occur.
        """

        assert {_, %{level: :not_provided, note: note}} =
                 Enum.find(unmet, fn {name, _} -> name == :cancellation end)

        assert note =~ "cgroups"
      end
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Launch/host-aware-set-never-drops"
    test "🔒 the host-aware set never drops what the static table already reported" do
      # The override adds; it must not replace. Losing per_call_tracing or the
      # self-reported measurement here would silently over-claim two other
      # FR-014 gaps while appearing to fix one.
      static = Backend.unmet(:delegated_cli) |> Enum.map(fn {name, _} -> name end)
      live = Launch.unmet_guarantees() |> Enum.map(fn {name, _} -> name end)

      assert Enum.all?(static, &(&1 in live)),
             "host-aware guarantees must extend the static set, never shrink it"
    end
  end

  defp launch(duration, ctx) do
    opts =
      Launch.port_options("/bin/sleep", [to_string(duration)], with_storage([], ctx))

    Port.open({:spawn_executable, Launch.wrapper_path()}, opts)
  end

  defp launch_wedged(duration, ctx) do
    wedged = "trap '' TERM; exec /bin/sleep #{duration}"
    opts = Launch.port_options("/bin/sh", ["-c", wedged], with_storage([], ctx))
    Port.open({:spawn_executable, Launch.wrapper_path()}, opts)
  end

  # Exact whole-command match, matching T038's anchoring: a loose pattern is
  # what makes a leak test report a leak that is not there.
  defp pids(duration) do
    {out, _} = System.cmd("sh", ["-c", "pgrep -f '#{probe_pattern(duration)}' || true"])
    String.split(out, "\n", trim: true)
  end

  defp reap(duration) do
    System.cmd("sh", ["-c", "pkill -f '#{probe_pattern(duration)}' || true"])
    :ok
  end

  # A confined launch carries the file the kernel executes, and Debian's `/bin` is
  # a link to `/usr/bin`, so the probe's argv there reads `/usr/bin/sleep`.
  defp probe_pattern(duration) do
    "^(/bin/sleep|#{Launch.resolve_command("/bin/sleep")}) #{duration}$"
  end

  defp unique_duration, do: @sleep_seconds + System.unique_integer([:positive])

  defp wait_until(fun, timeout_ms \\ 4_000, interval_ms \\ 100),
    do: Eventually.holds?(fun, timeout: timeout_ms, interval: interval_ms)
end
