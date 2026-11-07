defmodule Lagrange.ModelAccess.DelegatedConfinementTest do
  @moduledoc """
  A delegated CLI launched for one tenant cannot reach another's storage.

  ## This is the test that reads on Principle I

  `ex_sandbox`'s own confinement test proves the *mechanism* denies a sibling
  path. It is phrased in two arbitrary directories and must stay that way:
  that library treats ownership as an opaque reference it never interprets,
  and holds no tenant lifecycle logic.

  That leaves a gap the mechanism test cannot close by construction. A boundary
  that works but is never invoked confines nothing, and both halves would be
  green. **This** test is where tenancy is legal, so this is where the two are
  joined: tenant A's launch, tenant B's storage, refused.

  ## ⚠️ It exercises the REAL launch path, not a hand-built invocation

  Every assertion goes through `Cli.Launch.port_options/3`. T043's note
  records the failure this avoids: tests that drove a path the shipping code no
  longer used, and would have kept passing if that code were deleted. A test
  that assembled its own `bwrap`/`sandbox-exec` invocation here would prove the
  mechanism works — which is already proven, one layer down — while saying
  nothing about whether the CLI uses it.

  ## ⚠️ It FAILED when written, and the sequence is the point

  As written, every assertion here failed: `port_options/3` built a launch with
  no confinement in it. T107 had shipped `ExSandbox.Hardening.Confinement`, its
  own tests passed, and **nothing called it** — so the CLI was exactly as
  unconfined as R16 found it, with a green mechanism suite one layer down.

  T106a is the diff that turned this green. ⚠️ That is the
  same shape as the defect T109 found one layer down — `:cd` documented as the
  scoping control and never passed — and it is why "the mechanism landed" is
  not the same claim as "the gate is cleared".

  Two properties follow from confinement living in the launch path, and both
  are asserted below:

    * a launch built for tenant A is confined to A's storage, and
    * a launch built **without** a storage path does not silently proceed
      unconfined — the fail-open shape `005` R9b measured.

  ## Reaping through the added layer

  Confinement inserts something between the wrapper and the CLI, and a signal
  that stopped there would turn a working teardown into a leak. The last
  describe block measures that against **T038's rows**, not against `FR-011` —
  which T038 already measured as unmet on a host without cgroups.
  """
  use ExUnit.Case, async: true

  alias Lagrange.ModelAccess.Cli.Launch
  alias Lagrange.ModelAccess.TestSupport.Eventually

  setup do
    root =
      Path.join(System.tmp_dir!(), "delegated-confinement-#{System.unique_integer([:positive])}")

    # The sibling layout the sandbox storage root produces:
    # every tenant's storage directory under one root, so B is a `..` from A.
    tenant_a = Path.join(root, "tenant-a")
    tenant_b = Path.join(root, "tenant-b")
    File.mkdir_p!(tenant_a)
    File.mkdir_p!(tenant_b)

    File.write!(Path.join(tenant_a, "own.txt"), "a-can-read-this")
    File.write!(Path.join(tenant_b, "secret.txt"), "b-must-not-be-readable")

    on_exit(fn -> File.rm_rf(root) end)

    {:ok, root: root, tenant_a: tenant_a, tenant_b: tenant_b}
  end

  # Runs `command` through the SHIPPING launch path and reports what happened.
  #
  # ⚠️ Uses `Port.open/2` because that is what the backend's options are built
  # for -- `port_options/3` returns `Port.open` options, not `System.cmd` ones,
  # and going through anything else would be the hand-built invocation this
  # test exists to avoid.
  defp launch(command, args, opts) do
    port_opts = Launch.port_options(command, args, opts)
    port = Port.open({:spawn_executable, Launch.wrapper_path()}, port_opts)
    collect(port, [])
  end

  # ⚠️ MEASURED 2026-08-23: the `acknowledge/2` call is not optional, and
  # leaving it out does not fail -- it costs exactly 10s per launch. muontrap
  # applies back-pressure over a stdio window and, at exit, waits
  # `ACK_WAIT_TIMEOUT_MS` (`muontrap.c:103`, 10_000) for the acks that never
  # come before giving up and exiting anyway. Every assertion still passed, so
  # the only symptom was the wall clock: four launches, 40.1s of this module's
  # 44.5s. With the ack the same four are ~15ms each.
  #
  # The shipping reader does ack (`Cli.Events.acknowledge/2`, whose docstring
  # says "Not optional"); this hand-rolled loop had simply not copied it, which
  # is the same class of drift T043 records -- a test driving a path that
  # differs from the one that ships.
  defp collect(port, acc) do
    receive do
      {^port, {:data, data}} ->
        Lagrange.ModelAccess.Cli.Events.acknowledge(port, byte_size(data))
        collect(port, [data | acc])

      {^port, {:exit_status, status}} ->
        {status, acc |> Enum.reverse() |> IO.iodata_to_binary()}
    after
      15_000 ->
        Port.close(port)
        flunk("the launched process did not exit within 15s")
    end
  end

  describe "a delegated CLI launched for one tenant" do
    # ⚠️ THE CONTROL. Without it, a launch that fails for any reason at all --
    # a missing binary, a broken profile, a typo'd path -- satisfies the breach
    # assertion below perfectly. This is the assertion that distinguishes a
    # boundary from a launch that simply does not work.
    @tag subject: "Lagrange.ModelAccess.Cli.Launch/reads-tenant-storage"
    test "reads its own tenant's storage", %{tenant_a: tenant_a} do
      {status, out} =
        launch("/bin/cat", [Path.join(tenant_a, "own.txt")], storage_path: tenant_a)

      assert status == 0, "a tenant cannot read its own storage: #{out}"
      assert out =~ "a-can-read-this"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Launch/refused-another-tenant-storage"
    test "is refused another tenant's storage", %{tenant_a: tenant_a, tenant_b: tenant_b} do
      {status, out} =
        launch("/bin/cat", [Path.join(tenant_b, "secret.txt")], storage_path: tenant_a)

      refute status == 0,
             "tenant A read tenant B's storage through the shipping launch path: #{out}"

      refute out =~ "b-must-not-be-readable",
             "B's CONTENTS came back even though the exit status was non-zero"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Launch/refused-traversal-sibling-tenant"
    test "is refused a `..` traversal into a sibling tenant", %{
      tenant_a: tenant_a,
      tenant_b: tenant_b
    } do
      # Spelled as a traversal from inside A rather than as an absolute path:
      # these are different failures. An absolute path is denied by simply not
      # being permitted; `..` asks whether the boundary holds at its own edge,
      # which is how the sibling layout is actually reached.
      traversal = Path.join([tenant_a, "..", Path.basename(tenant_b), "secret.txt"])
      {status, out} = launch("/bin/cat", [traversal], storage_path: tenant_a)

      refute status == 0, "`..` traversal into a sibling tenant succeeded: #{out}"
      refute out =~ "b-must-not-be-readable", "the sibling's CONTENTS came back"
    end

    # The inverted posture (R16): this profile must NOT strip the credential the
    # way a tenant sandbox does, or the CLI cannot reach the model. A confinement
    # that denied B *and* stripped the credential would pass every assertion
    # above and be useless.
    #
    # ⚠️ The fix if this fails is NOT to weaken `@forbidden_env_fragments` --
    # R14 requires "a deliberate separate channel, never a weakening of that
    # list", and that list keeps credentials out of every tenant sandbox.
    @tag subject: "Lagrange.ModelAccess.Cli.Launch/still-reaches-credential-given"
    test "still reaches the credential it was given", %{tenant_a: tenant_a} do
      sentinel = "fake-key-sentinel-#{System.unique_integer([:positive])}"

      {status, out} =
        launch("/bin/sh", ["-c", "printf %s \"$CLAUDE_CODE_OAUTH_TOKEN\""],
          storage_path: tenant_a,
          env: [{"CLAUDE_CODE_OAUTH_TOKEN", sentinel}]
        )

      assert status == 0
      assert out =~ sentinel, "the credential did not survive the confinement profile"
    end
  end

  describe "a launch with no storage path" do
    # ⚠️ The fail-open case, and it is the one most likely to ship green.
    #
    # `005` R9b measured a limiter invoked with correct arguments, present in
    # the process tree, named in configuration, and silently not applied. The
    # analogue here is a `port_options/3` that confines when given a storage
    # path and launches wide open when not -- every test above passes, and
    # every real call site that forgets the option is unconfined.
    #
    # Whether the answer is a raise or a refusal tuple is open;
    # what it must not be is a launch that reaches another tenant's files.
    @tag subject: "Lagrange.ModelAccess.Cli.Launch/silently-launch-unconfined"
    test "does not silently launch unconfined", %{tenant_b: tenant_b} do
      target = Path.join(tenant_b, "secret.txt")

      result =
        try do
          launch("/bin/cat", [target], [])
        rescue
          e -> {:raised, e}
        end

      case result do
        {:raised, _} ->
          :ok

        {_status, out} ->
          # ⚠️ Asserted on the CONTENTS alone, deliberately. An earlier spelling
          # of this said `status == 0 and out =~ …`, which is wrong in the one
          # direction that matters: a read that succeeds and returns the file
          # would satisfy it whenever the exit status was anything but 0. The
          # question is never what the process exited with -- it is whether
          # another tenant's bytes came back.
          refute out =~ "b-must-not-be-readable",
                 """
                 A launch with no storage path read a tenant's storage.

                 This is the fail-open shape `005` R9b measured: confinement
                 that applies only when the caller remembers to ask for it is
                 indistinguishable from no confinement at every call site that
                 forgets.
                 """
      end
    end
  end

  # ── a narrowed egress reaches the profile ─────────────────────────────────

  describe "a launch with `egress: {:loopback_only, port}`" do
    # `ex_sandbox` proves the profile refuses a direct dial. This proves the
    # shipping launch path asks for it: an `:egress` that `port_options/3`
    # dropped would leave the designer's CLI with the open network, and
    # every test one layer down would stay green.
    #
    # The target stands in for a public host: a listener on this host's first
    # non-loopback address, so the refusal needs no internet. The unnarrowed
    # launch is the control -- a target nothing could reach would pass the
    # refusal too.
    setup do
      curl = System.find_executable("curl") || flunk("curl is not on PATH")
      ip = outside_ip() || flunk("this host has no non-loopback IPv4 address")

      {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, ip: {0, 0, 0, 0}])
      {:ok, port} = :inet.port(listen)
      acceptor = spawn(fn -> answer(listen) end)
      :ok = :gen_tcp.controlling_process(listen, acceptor)
      on_exit(fn -> Process.exit(acceptor, :kill) end)

      {:ok, curl: curl, url: "http://#{ip}:#{port}/"}
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Launch/reaches-target-without"
    test "reaches the target without it", %{curl: curl, url: url, tenant_a: tenant_a} do
      assert {0, "target"} =
               launch(curl, ["-sS", "--noproxy", "*", "-m", "5", url], storage_path: tenant_a)
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Launch/refused-direct-dial"
    test "🔒 is refused a direct dial with it", %{curl: curl, url: url, tenant_a: tenant_a} do
      {status, out} =
        launch(curl, ["-sS", "--noproxy", "*", "-m", "5", url],
          storage_path: tenant_a,
          egress: {:loopback_only, 9}
        )

      refute status == 0, "the narrowed launch dialled a non-loopback host directly: #{out}"
      refute out =~ "target"
    end
  end

  defp answer(listen) do
    case :gen_tcp.accept(listen) do
      {:ok, socket} ->
        :gen_tcp.send(socket, "HTTP/1.0 200 OK\r\ncontent-length: 6\r\n\r\ntarget")
        :gen_tcp.close(socket)
        answer(listen)

      {:error, _} ->
        :ok
    end
  end

  defp outside_ip do
    {:ok, interfaces} = :inet.getifaddrs()

    Enum.find_value(interfaces, fn {_name, opts} ->
      flags = opts |> Keyword.get_values(:flags) |> List.flatten()

      if :up in flags and :loopback not in flags,
        do: opts |> Keyword.get_values(:addr) |> Enum.find_value(&routable/1)
    end)
  end

  defp routable({a, _, _, _} = ip) when a not in [127, 169], do: ip |> :inet.ntoa() |> to_string()
  defp routable(_address), do: nil

  # ── T108: reaping through the added layer ────────────────────────────────

  describe "reaping is not made worse by the confinement profile (T108, FR-011)" do
    @describetag :reaping

    # ⚠️ WHAT THIS TASK MAY AND MAY NOT CLAIM.
    #
    # `FR-011` says no process survives its run. T038 MEASURED that this is
    # false on a host without cgroups for a descendant that leaves the
    # wrapper's child's process group (`setsid`). Jobs that stay in the group
    # are reaped, since the wrapper signals the group rather than one pid.
    # Confinement does not fix the escape and must not pretend to.
    #
    # The question here is strictly narrower: wrapping the launch in a profile
    # could ADD A PROCESS LEVEL between the wrapper and the CLI, and a signal
    # that stopped at that level would turn a working teardown into a leak.
    # So this compares against T038's rows -- not against `FR-011`.
    #
    # ⚠️ MEASURED, and the two platforms differ, which is why this asserts
    # behaviour rather than reasoning about the mechanism:
    #
    #   darwin  `sandbox-exec` EXECS INTO the target. Measured process tree:
    #           muontrap -> /bin/sleep, with no intervening pid. The added
    #           level does not exist at runtime; the profile is applied and
    #           then replaced by the CLI.
    #   linux   `bwrap` FORKS and remains as pid 1 of the new namespace, so
    #           the level is real. `--die-with-parent` (confinement.ex:242) is
    #           what keeps it from becoming a leak, and this measures that it
    #           does rather than trusting the flag -- the exact error `005` R9b
    #           and `015` T109 both record.

    @tag subject: "Lagrange.ModelAccess.Cli.Launch/foreground-child-survive-teardown"
    test "🔒 a foreground child does not survive teardown", %{tenant_a: tenant_a} do
      # The half of `FR-011` that DOES work without cgroups (T038 measured it
      # reliably reaped). If confinement broke the signal path, this is where
      # it would show, and it would be a regression rather than a known limit.
      duration = unique_duration()

      port = spawn_confined("/bin/sleep", [to_string(duration)], tenant_a)
      on_exit(fn -> reap(duration) end)

      assert wait_until(fn -> pids(duration) != [] end),
             "the probe process never started -- this test would pass vacuously"

      close(port)

      assert wait_until(fn -> pids(duration) == [] end),
             """
             A foreground child survived teardown THROUGH THE CONFINEMENT PROFILE.

             T038 measured this case as reliably reaped without the profile, so
             this is a regression introduced by confinement, not the known
             cgroup-less limit. The likely cause is a signal stopping at the
             added process level instead of reaching the CLI.
             """
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Launch/profile-process-itself-survive"
    test "🔒 the profile process itself does not survive", %{tenant_a: tenant_a} do
      # Distinguishes "the CLI was reaped" from "the whole tree was reaped".
      # On linux `bwrap` is a real process that could outlive its child; a
      # surviving sandbox leader holding a namespace open is a leak even when
      # the CLI inside it is gone, and the test above would not see it.
      duration = unique_duration()

      port = spawn_confined("/bin/sleep", [to_string(duration)], tenant_a)
      on_exit(fn -> reap(duration) end)

      assert wait_until(fn -> pids(duration) != [] end)

      close(port)

      assert wait_until(fn -> confiner_pids(duration) == [] end),
             """
             The confinement process outlived the run it was wrapping.

             On linux this is what `--die-with-parent` exists to prevent
             (confinement.ex:242). A surviving bwrap leader keeps a mount
             namespace alive, so this is a leak even though the CLI is gone.
             """
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Launch/narrowed-egress-launch-leaves-nothing"
    test "🔒 a narrowed-egress launch leaves neither its child nor its bridge", %{
      tenant_a: tenant_a
    } do
      # On Linux a narrowed egress puts a shell between the wrapper and
      # `bwrap`: it starts the host half of the loopback bridge in the
      # background, runs `bwrap` as a foreground child and stops the bridge
      # from an EXIT trap, so it cannot exec. dash dies of SIGTERM without
      # running that trap. MEASURED 2026-11-07 on Ubuntu 24.04, before the
      # wrapper signalled its child's process group: `--die-with-parent` took
      # `bwrap` and the sleep down with the shell, and the host-half `socat`
      # outlived the cancel, reparented to pid 1, one per cancelled run. On
      # macOS there is no bridge and this is the foreground case above
      # through a narrowed profile.
      duration = unique_duration()
      bridge_port = 20_000 + rem(duration, 40_000)

      port =
        spawn_confined("/bin/sleep", [to_string(duration)], tenant_a,
          egress: {:loopback_only, bridge_port}
        )

      on_exit(fn ->
        reap(duration)
        System.cmd("pkill", ["-f", bridge_pattern(bridge_port)])
      end)

      assert wait_until(fn -> pids(duration) != [] end),
             "the probe process never started -- this test would pass vacuously"

      # Linux builds the bridge; a launch that silently did not would make the
      # last assertion vacuous.
      if pid_namespace?(tenant_a) do
        assert wait_until(fn -> length(bridge_pids(bridge_port)) == 2 end),
               "the loopback bridge never started: #{inspect(bridge_pids(bridge_port))}"
      end

      close(port)

      assert wait_until(fn -> pids(duration) == [] and confiner_pids(duration) == [] end),
             """
             A narrowed-egress launch outlived its cancel: the child or the shell
             and confiner around it is still running.

             The bridge shell runs `bwrap` as a child, so only a signal to the
             wrapper's child's whole process group reaches it.
             """

      assert wait_until(fn -> bridge_pids(bridge_port) == [] end),
             "the loopback bridge outlived its launch: #{inspect(bridge_pids(bridge_port))}"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Launch/background-jobs-worse-t038-measured"
    test "🔒 background jobs are NO WORSE than T038 measured", %{
      tenant_a: tenant_a
    } do
      # T038 measures background jobs reaped without a profile, through the
      # wrapper's process-group signal. Without this, a confinement that
      # silently made reaping WORSE could hide behind the foreground test
      # above. Each branch names the mechanism that reaps on that host.
      duration = unique_duration()
      other = duration + 1

      port =
        spawn_confined(
          "/bin/sh",
          ["-c", "/bin/sleep #{other} & /bin/sleep #{duration}"],
          tenant_a
        )

      on_exit(fn ->
        reap(duration)
        reap(other)
      end)

      assert wait_until(fn -> pids(duration) != [] and pids(other) != [] end),
             "the probe processes never started -- this test would pass vacuously"

      close(port)

      cond do
        Launch.cgroup_base() != nil ->
          # A cgroup host reaps descendants via `cgroup.kill`, so the leak is
          # not expected here and the guarantee should actually hold.
          assert wait_until(fn -> pids(duration) == [] and pids(other) == [] end),
                 """
                 Background jobs survived on a host WITH a delegated cgroup.

                 `cleanup_all_children()` should have reaped these via the
                 cgroup, so `FR-011` is unmet on a host that can meet it. Check
                 whether the confinement layer is escaping the cgroup.
                 """

        pid_namespace?(tenant_a) ->
          # ⚠️ MEASURED 2026-08-23, and this branch is the promotion the
          # leak assertion that then closed this `cond` was written to force.
          #
          # T038 measured the leak on a host with no cgroup and concluded the
          # guarantee was unreachable there. That was measured WITHOUT a
          # profile. `bwrap --unshare-pid` (`confinement.ex:274`) makes the
          # confiner pid 1 of a new namespace, and when `--die-with-parent`
          # takes it down the kernel SIGKILLs everything left inside --
          # including the job `sh` never forwarded a signal to. Reaping here
          # does not come from muontrap's `cleanup_all_children()` at all.
          #
          # ⚠️ The cross-check the failure message demanded, done: in the same
          # container run, `delegated_cancellation_test.exs` -- the unconfined
          # baseline -- still passed, so its leak still leaks. The two agree
          # about the host. What changed is the launch, not the machine.
          #
          # ⚠️ `Cli.Launch.unmet_guarantees/0` has NOT been updated to match.
          assert wait_until(fn -> pids(duration) == [] and pids(other) == [] end),
                 """
                 Background jobs survived a launch confined in its own PID namespace.

                 `--unshare-pid` plus `--die-with-parent` should make this
                 unconditional -- the kernel reaps the namespace when its pid 1
                 exits, with no cooperation from `sh` required. A survivor means
                 either the profile lost one of those flags or the backgrounded
                 job escaped the namespace, and both are containment defects
                 rather than the known cgroup-less limit.
                 """

        true ->
          # No cgroup and no PID namespace (macOS: `sandbox-exec` execs into
          # the shell). The wrapper signals its child's process group, and the
          # background job never left it. MEASURED 2026-11-07: before the
          # group signal this branch leaked both sleeps.
          assert wait_until(fn -> pids(duration) == [] and pids(other) == [] end),
                 """
                 Background jobs survived a confined launch on a host WITHOUT a
                 cgroup, although they share the shell's process group.

                 `delegated_cancellation_test.exs` measures the same case without
                 the profile; if it passes, the profile is what made reaping
                 worse, most likely by moving the shell out of the group the
                 wrapper signals.
                 """
      end
    end
  end

  # ── helpers for T108 ──────────────────────────────────────────────────────
  #
  # ⚠️ Deliberately NOT shared with `delegated_cancellation_test.exs`. That file
  # measures the mechanism WITHOUT confinement and is the baseline this one is
  # compared against; a change to a shared helper would move both readings at
  # once and the comparison would silently stop meaning anything.

  defp spawn_confined(command, args, storage_path, opts \\ []) do
    port_opts = Launch.port_options(command, args, [storage_path: storage_path] ++ opts)
    Port.open({:spawn_executable, Launch.wrapper_path()}, port_opts)
  end

  # Teardown the way the backend does it: `Port.close/1` sends stdin EOF, and
  # the wrapper's own SIGTERM -> `delay_to_sigkill` -> SIGKILL runs in C from
  # there. Going around it with `Process.exit` would measure a path the
  # backend never takes.
  defp close(port) do
    Port.close(port)
    :ok
  rescue
    ArgumentError -> :ok
  end

  # Exact whole-command match against a per-test unique duration. T038's
  # moduledoc records why this is anchored: a loose `ps | grep` pattern matched
  # the wrapper's own argv and reported 3 processes where 1 existed.
  defp pids(duration) do
    {out, _} = System.cmd("sh", ["-c", "pgrep -f '#{probe_pattern(duration)}' || true"])
    String.split(out, "\n", trim: true)
  end

  # ⚠️ THE ANCHOR MUST ACCEPT THE PATH THE LAUNCH RESOLVES TO, not only the one
  # this file passed in, and the two are not the same path on every host.
  #
  # `confine/3` resolves the executable through its symlinks before the profile
  # wraps it (`delegated_cli.ex:265`, `confinement.ex:170`), because the profile
  # is evaluated against the file that is actually exec'd. Debian merges `/bin`
  # into `/usr/bin` -- `/bin -> usr/bin` -- so the probe's argv reads
  # `/usr/bin/sleep <duration>` and a `^/bin/sleep` anchor matches nothing.
  # MEASURED 2026-08-23 inside the isolation harness, one probe live:
  #
  #     pgrep -c -f '^/bin/sleep 7201'      -> 0
  #     pgrep -c -f '^/usr/bin/sleep 7201'  -> 1
  #
  # ⚠️ The two tests above then failed with **"the probe process never
  # started"** -- this file's own vacuity control, reporting a broken launch.
  # The launch was fine. The matcher was looking for an argv the confinement
  # layer stopped producing, so a probe defect wore the costume of a mechanism
  # defect on the one platform where the mechanism is real. macOS has a real
  # `/bin/sleep`, resolution is a no-op there, and it never showed.
  #
  # Both spellings are matched rather than only the resolved one: a launch that
  # is not confined carries the command unresolved, and the anchoring T038
  # records as load-bearing holds either way -- `^(a|b) <duration>$` is still an
  # exact whole-command match, just against two known commands instead of one.
  defp probe_pattern(duration) do
    "^(" <> Enum.join(probe_commands(), "|") <> ") #{duration}$"
  end

  defp probe_commands do
    Enum.uniq(["/bin/sleep", ExSandbox.Hardening.Confinement.resolve_executable("/bin/sleep")])
  end

  # The confiner wrapping THIS run specifically -- matched by the unique
  # duration in its argv, so a concurrent test's sandbox is never counted.
  #
  # ⚠️ No `sh -c`, and no `pgrep -a`. Both are load-bearing, for two different
  # reasons, and the first is what makes the second unnecessary.
  #
  # The self-match this once worked around was never `pgrep`'s: it was the
  # **shell's**. `sh -c "pgrep -f '<pattern>'"` gives `sh` a process whose own
  # argv contains the pattern, duration and all, so the searcher matches the
  # search. `pgrep` excludes its own pid but knows nothing of its parent.
  # MEASURED on this host, one `/bin/sleep <duration>` running:
  #
  #     System.cmd("pgrep", ["-f", pattern])          -> 1 pid   (the sleep)
  #     System.cmd("sh", ["-c", "pgrep -a -f ..."])   -> 4 pids  (+ sh, + beam)
  #
  # `System.cmd/3` execs directly, with no shell in the chain, so nothing but
  # the intended targets carries the pattern and the duration can go back into
  # the pattern where it belongs -- which is how the three sibling helpers
  # (`pids/1` here and in the cancellation and termination tests) have always
  # matched.
  #
  # ⚠️ And `-a` must stay off. It prints every match's FULL COMMAND LINE, and
  # `out` flows into the assertion messages above -- so a failing test would
  # print the argv of every `sandbox-exec`/`bwrap` process on the host,
  # credentials included. That is the same class of exposure as `pgrep -fl`,
  # from a test whose whole subject is containment. Bare `pgrep -f` prints pids
  # and nothing else.
  #
  # A non-match must stay distinguishable from a broken probe: pgrep exits 1
  # when nothing matched and >1 on its own failure, and only the former is an
  # empty list. Returning `[]` for a syntax error would make the assertion above
  # pass vacuously, which is T038's defect wearing the opposite sign.
  defp confiner_pids(duration) do
    case System.cmd("pgrep", ["-f", "(sandbox-exec|bwrap).*#{duration}"]) do
      {out, 0} -> String.split(out, "\n", trim: true)
      {_out, 1} -> []
      {_out, status} -> flunk("pgrep failed with status #{status}; the probe is broken")
    end
  end

  # Both halves of the loopback bridge for `bridge_port`: the host half dials
  # `TCP:127.0.0.1:<port>`, the namespace half listens on `TCP-LISTEN:<port>,`.
  # The bridge shell carries the port only as a bare argument, so it is not
  # counted here; `confiner_pids/1` counts it. Pids only, as there. The
  # launch resolves `socat`, and Ubuntu's resolves to `socat1`.
  defp bridge_pids(bridge_port) do
    case System.cmd("pgrep", ["-f", bridge_pattern(bridge_port)]) do
      {out, 0} -> String.split(out, "\n", trim: true)
      {_out, 1} -> []
      {_out, status} -> flunk("pgrep failed with status #{status}; the probe is broken")
    end
  end

  defp bridge_pattern(bridge_port),
    do: "socat1? .*(127\\.0\\.0\\.1:#{bridge_port}$|LISTEN:#{bridge_port},)"

  # Whether the shipping profile puts this launch in its own PID namespace,
  # asked of the profile itself rather than inferred from `:os.type()`.
  #
  # ⚠️ This is an inspection of what `port_options/3` would build, not a
  # hand-assembled invocation -- the thing the moduledoc forbids. The
  # distinction is that nothing here is launched: the flags are read back from
  # the same call the backend makes, so a profile that stopped unsharing the
  # namespace moves this predicate instead of quietly leaving the assertion
  # above pointed at a mechanism that is not there.
  defp pid_namespace?(storage_path) do
    {:ok, %{args: args}} =
      ExSandbox.Hardening.Confinement.confine({"/bin/true", []}, permit_path: storage_path)

    "--unshare-pid" in args
  end

  defp reap(duration) do
    System.cmd("sh", ["-c", "pkill -f '#{probe_pattern(duration)}' || true"])
    :ok
  end

  # Long enough to outlive the test so a survivor is detectable; unique so a
  # previous failed run's leftovers cannot be miscounted as this run's.
  defp unique_duration, do: 7_200 + System.unique_integer([:positive])

  defp wait_until(fun, timeout_ms \\ 4_000, interval_ms \\ 100),
    do: Eventually.holds?(fun, timeout: timeout_ms, interval: interval_ms)
end
