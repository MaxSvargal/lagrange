defmodule Lagrange.ModelAccess.DelegatedLaunchTest do
  @moduledoc """
  The delegated-CLI launch surface.

  These cover the two obligations R20 records as **silent** failures. Both
  produce a run that looks successful and empty rather than one that crashes,
  so neither would be noticed without a test that names it:

    * omitting `--capture-output` yields exit 0 and zero bytes; and
    * the child must be launched through the muontrap wrapper, since `FR-011`'s
      orphan prevention is the wrapper's and not this module's.
  """

  use ExUnit.Case, async: true
  use Lagrange.ModelAccess.TestSupport.DelegatedCliCase

  alias Lagrange.ModelAccess.Backend
  alias Lagrange.ModelAccess.Backend.DelegatedCli
  alias Lagrange.ModelAccess.Cli.Provenance
  alias Lagrange.ModelAccess.Cli.Launch

  describe "🔒 the wrapper is what gets launched (FR-010, FR-011)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/port-options-invoke-muontrap-wrapper"
    test "port options invoke the muontrap wrapper, not the CLI directly" do
      # Launching the CLI directly would lose stdin-EOF orphan prevention
      # entirely -- a cancelled run would leave the harness running with nothing
      # holding its lifecycle. The indirection IS the guarantee.
      assert Launch.wrapper_path() =~ "muontrap"
      assert File.exists?(Launch.wrapper_path()), "the muontrap wrapper is not built"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/command-args-passed-through-wrapper"
    test "the command and its args are passed through to the wrapper after `--`", ctx do
      opts = Launch.port_options("sh", ["-p", "hello"], with_storage([], ctx))
      args = Keyword.fetch!(opts, :args)

      assert "--" in args, "the wrapper needs `--` to separate its own flags from the child's"

      [_wrapper_flags, child] = Enum.chunk_by(args, &(&1 == "--")) |> Enum.reject(&(&1 == ["--"]))

      # ⚠️ There is a CONFINEMENT LAYER between the wrapper and the CLI now,
      # so the child is the profile launcher and the CLI is its
      # tail. This test previously asserted `[resolved, "-p", "hello"]` and
      # broke when confinement landed -- correctly: the shape it pinned did
      # change. What it was really pinning has not, and is re-asserted below.
      #
      # ⚠️ And there is now a STDIN LAYER outside the confinement one, which
      # broke this assertion a second time for the same good reason.
      #
      # It is peeled here rather than tolerated: everything below is about what
      # the confiner and the CLI are, and it must keep asking that of the same
      # two things it always did.
      [shell, "-c", script, "sh" | confined] = child

      assert Path.basename(shell) in ~w(sh dash bash),
             "expected a shell to hold the redirect, got #{shell}"

      assert script =~ "</dev/null", """
      The stdin redirect is gone from the launch. Nothing fails when it goes:
      the CLI waits its full 3 s timeout and proceeds, so the only symptom is
      that every model call is 3 s slower than it reads.
      """

      assert script =~ "exec ", """
      The shell no longer `exec`s. It would then remain as a process between
      the wrapper and the confiner, and `FR-011`'s reaping -- which is already
      only the immediate child on a host without cgroups -- would signal the
      shell instead of the confined run.
      """

      refute script =~ "hello", """
      The argv was interpolated into the shell script instead of being passed
      as positional parameters. A prompt containing a quote is then shell
      syntax, in the one place that decides what gets executed.
      """

      [confiner | rest] = confined

      assert String.starts_with?(confiner, "/"),
             "the confinement launcher was not resolved to an absolute path"

      assert Path.basename(confiner) in ~w(bwrap sandbox-exec),
             "expected a known path-confinement facility, got #{confiner}"

      # ⚠️ MuonTrap resolves the command to an ABSOLUTE path before handing it to
      # the wrapper, which is a property worth pinning rather than tolerating:
      # the wrapper execs a resolved binary instead of performing its own PATH
      # lookup, so what gets launched cannot be changed by the child's
      # env between the availability check and the exec.
      #
      # ⚠️ Asserted on the TAIL rather than on a fixed index: the confiner's own
      # flags differ per platform (`bwrap` takes many, `sandbox-exec` takes
      # `-p <profile>`), and pinning a position would encode one platform's
      # argument count as though it were the guarantee.
      assert ["-p", "hello"] == Enum.take(rest, -2)

      resolved = rest |> Enum.drop(-2) |> List.last()

      assert String.starts_with?(resolved, "/"),
             "the command was not resolved to an absolute path"

      # ⚠️ The SYMLINK IS FOLLOWED. `sh` is one on Debian, and `claude` is one
      # into its version directory everywhere it is installed.
      assert File.read_link(resolved) == {:error, :einval}, """
      The invoked command is still a symlink. The grant is written against the
      resolved target, so a launch by the link is granted nothing on linux and
      matches no path filter on darwin.
      """

      # And it is still the SAME FILE the name resolves to -- following the link
      # must not become launching something else. Compared by inode rather than
      # by path, because the path is the thing that just changed.
      link = System.find_executable("sh")

      assert File.stat!(resolved).inode == File.stat!(link).inode,
             "the resolved path is not the same file `sh` names"
    end
  end

  describe "a command reached through a chain of links" do
    @tag subject: "Lagrange.ModelAccess.Cli.Launch/command-behind-link-chain-runs"
    test "runs, because its grant names the file the kernel executes", ctx do
      tools = storage_path(ctx) <> "-tools"
      near = tools <> "-near"
      far = tools <> "-far"
      File.mkdir_p!(tools)
      File.ln_s!(tools, near)
      File.ln_s!(near, far)

      on_exit(fn ->
        File.rm(far)
        File.rm(near)
        File.rm_rf(tools)
      end)

      tool = Path.join(tools, "tool")
      File.write!(tool, "#!/bin/sh\necho ran\n")
      File.chmod!(tool, 0o755)

      opts = Launch.port_options(Path.join(far, "tool"), [], with_storage([], ctx))

      ["--", _shell, "-c", _script, "sh", confiner | rest] =
        Enum.drop_while(Keyword.fetch!(opts, :args), &(&1 != "--"))

      assert System.cmd(confiner, rest, stderr_to_stdout: true) == {"ran\n", 0}
    end
  end

  describe "🔒 the child is told it is inside bubblewrap when it is (FR-003)" do
    # ⚠️ MEASURED 2026-09-15 on the production host. Every Studio run failed
    # before it produced a single event, and the whole of the 93 bytes it wrote
    # before exiting 1 was:
    #
    #     --dangerously-skip-permissions cannot be used with root/sudo
    #     privileges for security reasons
    #
    # `invocation_args/2` passes `--permission-mode bypassPermissions`, which
    # the CLI gates on `getuid() === 0 && IS_SANDBOX !== "1" &&
    # !CLAUDE_CODE_BUBBLEWRAP`, and `axonn@.service` execs the release through
    # `unshare --user --map-auto --map-root-user` -- so the BEAM and every
    # child of it read uid 0 inside that user namespace. Nothing in the
    # platform's own test suite launches under that mapping, which is why this
    # asserts on the env the launch BUILDS rather than on a run.
    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/confined-env-carries-claude-code"
    test "the confined env carries CLAUDE_CODE_BUBBLEWRAP under bwrap", ctx do
      opts = Launch.port_options("claude", ["-p", "x"], with_storage([], ctx))
      env = Keyword.fetch!(opts, :env)
      confiner = opts |> Keyword.fetch!(:args) |> Enum.find(&String.ends_with?(&1, "bwrap"))

      stated = stated_bubblewrap(env)

      if confiner do
        assert stated == [{"CLAUDE_CODE_BUBBLEWRAP", "1"}], """
        The launch confines with bwrap and did not say so, so a run under a
        user namespace that maps the platform to uid 0 is refused by the CLI
        before it emits anything.
        """
      else
        assert stated == [], """
        This host does not confine with bwrap -- `:dev` on macOS uses
        `sandbox-exec` -- and claiming bubblewrap tells the CLI to skip its own
        sandboxing on the strength of a boundary that is not there.
        """
      end
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/never-strength-caller-saying"
    test "🔒 and never on the strength of a caller saying so", ctx do
      opts =
        Launch.port_options(
          "claude",
          ["-p", "x"],
          with_storage([env: [{"CLAUDE_CODE_BUBBLEWRAP", "1"}]], ctx)
        )

      env = Keyword.fetch!(opts, :env)
      confiner = opts |> Keyword.fetch!(:args) |> Enum.find(&String.ends_with?(&1, "bwrap"))

      stated = stated_bubblewrap(env)

      if confiner do
        assert stated == [{"CLAUDE_CODE_BUBBLEWRAP", "1"}]
      else
        assert stated == [],
               "a caller widened the CLI's own root gate by supplying the name itself"
      end
    end
  end

  # MuonTrap's validation leaves the env as charlists.
  defp stated_bubblewrap(env) do
    for {name, value} <- env, name == ~c"CLAUDE_CODE_BUBBLEWRAP" do
      {to_string(name), to_string(value)}
    end
  end

  describe "🔒 --capture-output is present, or the output is silently empty (R20)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/wrapper-told-forward-output"
    test "the wrapper is told to forward output", ctx do
      args =
        Launch.port_options("claude", ["-p", "x"], with_storage([], ctx))
        |> Keyword.fetch!(:args)

      assert "--capture-output" in args, """
      The wrapper was not given --capture-output, so it will not forward the
      child's stdout at all.

      MEASURED consequence: exit status 0, zero bytes captured, NO ERROR. The run
      reports success with an empty transcript, which FR-028 would record as
      `:unmeterable` -- filing the defect rather than surfacing it.

      This flag is emitted by MuonTrap only when `:log_output` or `:logger_fun`
      is set (`port.ex:96-97`), which is why `port_options/1` sets `:log_output`
      despite never using the Logger. Do not remove it as dead configuration.
      """
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/port-opened-stream-mode-partial"
    test "the port is opened in :stream mode so partial lines arrive as they come", ctx do
      opts = Launch.port_options("claude", [], with_storage([], ctx))

      assert :stream in opts,
             "without :stream the port delivers line-framed data using ITS OWN framing, " <>
               "which defeats the point of owning the buffer (FR-015)"

      assert :binary in opts
      assert :exit_status in opts, "the exit status is how FR-013 distinguishes its outcomes"
    end
  end

  describe "🔒 lossless line splitting is the module's, not Daemon's (FR-015, R17)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/remainder-longer-daemon-256-byte"
    test "a remainder longer than Daemon's 256-byte cap is held whole" do
      # This is the exact defect: `MuonTrap.Daemon.trim_buffer/1` would keep 256
      # bytes of this and discard the head.
      partial = String.duplicate("z", 900)

      assert {[], remainder} = Lagrange.ModelAccess.Cli.Events.split_lines(partial)

      assert byte_size(remainder) == 900,
             "the remainder came back #{byte_size(remainder)} bytes, not 900 -- " <>
               "the head was discarded exactly as Daemon discards it"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/trailing-partial-after-complete-lines"
    test "a trailing partial after complete lines is also held whole" do
      # The second of split_lines/1's two remainder paths. Capping only one is a
      # defect that hides from a test exercising the other.
      data = "first\n" <> String.duplicate("q", 700)

      assert {["first"], remainder} = Lagrange.ModelAccess.Cli.Events.split_lines(data)
      assert byte_size(remainder) == 700
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/chunk-ending-exactly-newline-leaves"
    test "a chunk ending exactly on a newline leaves nothing held" do
      assert {["a", "b"], ""} = Lagrange.ModelAccess.Cli.Events.split_lines("a\nb\n")
    end
  end

  describe "availability is reported before capacity is consumed (FR-003)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/absent-binary-reported-name-actionable"
    test "an absent binary is reported by name with an actionable detail" do
      # A reason alone names the class of problem; the operator acts on the
      # instance, so the detail has to name the binary.

      LagrangeTestKit.Config.with_config(:lagrange_model_access, %{
        DelegatedCli => [command: "axonn-definitely-not-a-real-binary"]
      })

      assert %Backend.Availability{available?: false, reason: :absent, detail: detail} =
               Backend.availability()

      assert detail =~ "axonn-definitely-not-a-real-binary"
    end

    @tag subject:
           "Lagrange.ModelAccess.Cli.Provenance/availability-never-reports-unauthenticated-test"
    test "🔒 availability never reports :unauthenticated, which it cannot test without spending" do
      # The only way to test authentication is to make a model call, which
      # consumes the capacity FR-003 says must not be spent before the report.
      # Guessing it here would be a report the platform did not observe.
      assert Backend.availability().reason != :unauthenticated
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/backend-declares-kind-fr-001"
    test "the backend declares its kind (FR-001)" do
      assert Backend.kind() == :delegated_cli
      assert Backend.kind() in Backend.kinds()
    end
  end

  describe "🔒 the unmet guarantees are recorded, not implied (FR-014)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/tracing-consumption-both-declared-gaps"
    test "tracing and consumption are both declared as gaps for this kind" do
      unmet = Backend.unmet(:delegated_cli) |> Map.new()

      assert %{level: :not_provided} = unmet[:per_call_tracing]
      assert %{level: :self_reported} = unmet[:consumption_measurement]

      refute Map.has_key?(unmet, :run_ownership),
             "run ownership is non-negotiable for both kinds (FR-004) and must not appear as a gap"
    end
  end

  describe "🔒 which binary the run executed is recorded as evidence (D14a)" do
    # ⚠️ These two are about RESOLUTION AND CONTENT, not about `claude`. Left
    # pointing at the configured name they asserted that the developer's own
    # CLI was installed: on a host without it `resolve_executable/1` returns
    # the name unchanged, so `evidence.path` stayed "claude" and the refute
    # below compared it with itself, while the digest streamed a file that is
    # not there:
    #
    #     ** (File.Error) could not stream "claude": no such file or directory
    #
    # Rebound to a binary every host has. Not one assertion changes -- the
    # same resolution, symlink-following, digest and size logic runs, and it
    # now runs everywhere instead of only where the CLI happens to be
    # installed. The claude-specific part was never what these asserted.
    setup do
      previous = Lagrange.Config.get_env(:lagrange_model_access, DelegatedCli, [])

      LagrangeTestKit.Config.with_config(:lagrange_model_access, %{
        DelegatedCli => Keyword.put(previous, :command, "sh")
      })

      :ok
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/evidence-names-resolved-file-content"
    test "the evidence names the resolved file and its content, not the configured name" do
      evidence = Provenance.executable_evidence()

      # ⚠️ The point of the whole record. `command/0` is the string "claude";
      # the evidence must be about a FILE.
      refute evidence.path == Provenance.command()
      assert String.starts_with?(evidence.path, "/")
      assert File.read_link(evidence.path) == {:error, :einval}, "the evidence names a symlink"

      # Identified by content. `dev`+`inode` was the cheaper option and it is
      # the one D14a's own measurement rules out: the current inode carries 11
      # hard links, self-update never unlinks old versions, and a stale
      # reference therefore keeps resolving without ever raising ENOENT.
      assert "sha256:" <> hex = evidence.digest
      assert String.length(hex) == 64
      assert evidence.size == File.stat!(evidence.path).size
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/digest-exact-file-name-resolves"
    test "the digest is of that exact file, not of a name that resolves to it" do
      evidence = Provenance.executable_evidence()

      expected =
        evidence.path
        |> File.stream!(2_097_152)
        |> Enum.reduce(:crypto.hash_init(:sha256), &:crypto.hash_update(&2, &1))
        |> :crypto.hash_final()
        |> Base.encode16(case: :lower)

      assert evidence.digest == "sha256:" <> expected
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/version-path-merely-claims-labelled"
    test "a version the path merely claims is labelled, and an unclaimed one is :unknown" do
      # `versions/<v>` is the installer's naming convention, so what it yields
      # is a claim about the installer rather than an observation of the file.
      # A path not carrying that shape must not be mined for a plausible leaf.
      assert %{host_version: :unknown} = Provenance.executable_evidence("/bin/sh")
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/cross-check-unverifiable-against-real"
    test "⚠️ the cross-check is UNVERIFIABLE against the real init event, and says so" do
      # ⚠️ D14a's write-up states the child-reported version is "already parsed
      # at delegated_cli.ex:517". MEASURED against the verbatim v2.1.41 recording
      # below and the one in `delegated_protocol_test.exs`: that line number is
      # `funding_source/2` reading `apiKeySource`, and **no init event carries a
      # version field at all**. The premise is refuted, so the cross-check has
      # nothing to check today.
      #
      # This test exists to keep that visible. If it ever fails because a real
      # init event began carrying `"version"`, the correct response is to
      # delete this test and assert the match -- not to loosen the check.
      init = %{
        "type" => "system",
        "subtype" => "init",
        "session_id" => "580fb97f-63d0-4d05-b84b-b243c82539b1",
        "model" => "claude-opus-4-6",
        "apiKeySource" => "none",
        "uuid" => "f3a5985f-327f-42fc-a7ac-61129bf40050"
      }

      assert Provenance.child_reported_version(init) == :unknown

      assert Provenance.verify_executable!(
               Provenance.executable_evidence(),
               init
             ) ==
               :unverifiable,
             """
             The cross-check reported a result it did not earn. `:unverifiable`
             is a third value precisely so that "nothing to compare" can never
             be read as "compared and agreed".
             """
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/disagreement-between-host-child-loud"
    test "a disagreement between host and child is LOUD, and names neither as authoritative" do
      evidence = %{
        path: "/somewhere/versions/2.1.41",
        digest: "sha256:" <> String.duplicate("0", 64),
        size: 1,
        host_version: "2.1.41"
      }

      assert Provenance.verify_executable!(evidence, init_reporting("v2.1.41")) ==
               :match,
             "a leading `v` is presentation, not a different binary"

      error =
        assert_raise ArgumentError, fn ->
          Provenance.verify_executable!(evidence, init_reporting("2.1.7"))
        end

      message = Exception.message(error)
      assert message =~ "2.1.41"
      assert message =~ "2.1.7"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/version-floor-met-above-missed"
    test "the version floor is met at it and above it, and missed below it" do
      # `model-access/FR-014`. One attribute holds the floor; these read it
      # rather than restating the number, so raising the floor is one edit.
      floor = Provenance.minimum_version()

      assert Provenance.child_meets_version_floor?(init_reporting(floor)),
             "the floor itself must be acceptable, or the floor is really the next release"

      assert Provenance.child_meets_version_floor?(init_reporting("2.9.0"))

      assert Provenance.child_meets_version_floor?(init_reporting("v" <> floor)),
             "a leading `v` is presentation, not a different binary"

      refute Provenance.child_meets_version_floor?(init_reporting("2.1.211")),
             """
             2.1.211 forwards sub-agent text at ONE level only. A partial forward is
             the failure the floor exists to prevent: a transcript quieter than the
             run, with nothing saying so.
             """

      refute Provenance.child_meets_version_floor?(init_reporting("2.1.41"))
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/child-say-version-below-floor"
    test "🔒 a child that will not say its version is below the floor" do
      # MEASURED: v2.1.41's init carries no `version` key at all, so "did not
      # say" and "too old" are the same population. Treating silence as
      # acceptable admits exactly the releases the floor excludes.
      refute Provenance.child_meets_version_floor?(%{
               "type" => "system",
               "subtype" => "init",
               "model" => "claude-opus-4-6"
             })

      # An unreadable answer is not a passing one either.
      refute Provenance.child_meets_version_floor?(init_reporting("nightly"))
      refute Provenance.child_meets_version_floor?(init_reporting(""))
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/spelling-current-child-uses-read"
    test "🔒 the spelling a CURRENT child uses is read, and clears the floor" do
      # MEASURED 2026-09-01, v2.1.238, confined, through
      # `Lagrange.ModelAccess.Cli.invoke/3`: the init line carries
      # `claude_code_version`, not `version`. The keys below are that line's,
      # trimmed to the ones this assertion is about.
      #
      # And why this test exists at all: with only `"version"` read, this event
      # answered `:unknown`, an unknown version is below the floor, and every
      # real invocation was refused with `:cli_version_below_floor` -- a check
      # meant to refuse an OLD binary refusing the current one.
      init = %{
        "type" => "system",
        "subtype" => "init",
        "claude_code_version" => "2.1.238",
        "session_id" => "83d94a7d-e5a2-4afb-b179-eb8fe7ead6a9",
        "model" => "claude-sonnet-5",
        "apiKeySource" => "none"
      }

      assert Provenance.child_reported_version(init) == "2.1.238"
      assert Provenance.child_meets_version_floor?(init)
    end

    defp init_reporting(version) do
      %{"type" => "system", "subtype" => "init", "version" => version}
    end
  end

  describe "the digest is cached, and the cache cannot outlive the file's content" do
    setup do
      path =
        Path.join(System.tmp_dir!(), "delegated-cli-digest-#{System.unique_integer([:positive])}")

      File.write!(path, "first")
      on_exit(fn -> File.rm(path) end)

      %{path: path}
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/hashing-same-file-twice-hashes"
    test "hashing the same file twice hashes it once", %{path: path} do
      # The first read is the one that hashes. It returns the string it built,
      # not the copy `:persistent_term.put/2` made of it, so the comparison
      # below is between two reads of the cache rather than against that first.
      _warm = Provenance.executable_evidence(path).digest
      cached = Provenance.executable_evidence(path).digest

      # ⚠️ `:erts_debug.same/2` rather than `==`: re-hashing produces an equal string, so
      # equality is the one comparison that cannot see the 106 ms this avoids.
      assert :erts_debug.same(cached, Provenance.executable_evidence(path).digest)
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/content-changed-under-path-re"
    test "⚠️ content that changed under the path is re-hashed", %{path: path} do
      before = Provenance.executable_evidence(path).digest

      # This is the failure a path-keyed cache would produce, and it is worse
      # than no cache: evidence naming the previous binary's content as the
      # current run's. Self-update flipping the symlink is exactly this.
      File.write!(path, "second, and a different length")

      refute Provenance.executable_evidence(path).digest == before
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Provenance/unreadable-path-cached-unreadable"
    test "an unreadable path is not cached as unreadable" do
      absent =
        Path.join(System.tmp_dir!(), "delegated-cli-absent-#{System.unique_integer([:positive])}")

      assert Provenance.executable_evidence(absent).digest == :unavailable

      # A missing binary is a condition that clears -- somebody installs it.
      # Caching the refusal would keep answering about a host that has changed.
      File.write!(absent, "installed")
      on_exit(fn -> File.rm(absent) end)

      assert "sha256:" <> _hex = Provenance.executable_evidence(absent).digest
    end
  end
end
