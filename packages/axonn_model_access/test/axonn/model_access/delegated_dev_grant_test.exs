defmodule Axonn.ModelAccess.DelegatedDevGrantTest do
  @moduledoc """
  The dev-only confinement grant is **absent** from this build, and nothing at
  runtime can add it (028 T033, owner decision Q20).

  ## ⚠️ This file is the negative control, and it is the task rather than a bonus

  Q20 widened the profile so that a confined CLI can reach its own scratch
  directory under `/tmp` — a path that is a string literal in the shipped
  binary, which `TMPDIR` therefore cannot move. The grant is real: inside a
  `:dev` build a confined child can read and write every Claude Code session
  scratchpad belonging to that uid on the host.

  What makes that survivable is one property and no other: **the set is
  compile-time and empty unless the build says otherwise.** A test that only
  checks the permissive direction — that a grant, once configured, works — is
  green whether the gate is right way round or inverted, and would stay green
  the day the grant reached production. So the assertions here are that it is
  *not* there, and that it cannot be put there without a rebuild.

  The permissive direction is asserted where it belongs: behaviourally, against
  `sandbox-exec` itself, in the `ex_sandbox` library's own suite.

  ## The dev-only CREDENTIAL channel is held to the same standard

  `dev_credential_env/0` is the second thing `config/dev.exs` alone may switch
  on, added for the same host and measured the same way: confined on darwin the
  CLI cannot reach the login keychain and reports `Not logged in`, and the
  alternative -- granting `~/Library/Keychains` -- hands a confined child every
  secret on the machine. It is a narrower widening, not an absent one, so it
  gets the negative control, the runtime-immunity check and the split into a
  testable pure half exactly as the subpath grant does.
  """
  # Sync: swaps the node-wide `Axonn.ModelAccess.Backend.DelegatedCli` config and OS variables.
  use Axonn.ModelAccess.TestSupport.DelegatedCliCase, async: false

  alias Axonn.ModelAccess.Backend.DelegatedCli
  alias Axonn.ModelAccess.Cli.Launch
  alias Axonn.ModelAccess.Cli.Env

  describe "🔒 the gate is closed on this build" do
    @tag subject: "Axonn.ModelAccess.Cli.Launch/extra-subpath-granted"
    test "no extra subpath is granted", ctx do
      assert Launch.permit_extra_subpaths(storage_path(ctx)) == [], """
      This build grants a confined CLI a path outside its own storage.

      Only `config/dev.exs` may set `:permit_extra_subpaths`. Seeing a value
      here means it has been set for the test build too — and a value that
      reaches `:test` is one line from reaching `:prod`.
      """
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/profile-shipping-path-builds-names"
    test "and the profile the shipping path builds names no such grant", ctx do
      args =
        Launch.port_options("/bin/echo", ["hi"], with_storage([], ctx))
        |> Keyword.fetch!(:args)

      profile = Enum.find(args, "", &String.contains?(&1, "(version 1)"))

      # ⚠️ A string assertion, deliberately, and only in this direction. Absence
      # from the profile is conclusive on its own -- `sandbox-exec` cannot grant
      # what is not written -- while PRESENCE in the string proves nothing about
      # what the kernel does with it, which is why the positive direction is a
      # behavioural test elsewhere.
      refute profile =~ "/tmp/claude", """
      The dev-only grant is in the profile this build generates.
      """

      refute profile =~ "claude-", "a uid-suffixed scratch grant reached this build's profile"
    end

    # `model-access/FR-016/S3`. ⚠️ The two assertions above are vacuous for the
    # build that actually carried the grant: `permit_extra_subpaths` is read with
    # `Application.compile_env/3`, so under `MIX_ENV=test` it is `[]` whatever
    # `config/dev.exs` says. The only way to observe the `:dev` profile from here
    # is to read the one file allowed to set it -- which is also the file a
    # future edit would put the grant back into.
    @tag subject: "Axonn.ModelAccess.Cli.Launch/other-build-configures-one-either"
    test "🔒 and no OTHER build configures one either" do
      dev_config = Path.expand("../../../../../config/dev.exs", __DIR__)
      assert File.exists?(dev_config), "expected `config/dev.exs` at #{dev_config}"

      source = File.read!(dev_config)

      configured =
        source
        |> String.split("\n")
        |> Enum.reject(&String.starts_with?(String.trim_leading(&1), "#"))
        |> Enum.filter(&(&1 =~ "permit_extra_subpaths"))

      assert configured == [], """
      `config/dev.exs` configures `:permit_extra_subpaths` again:

      #{Enum.join(configured, "\n")}

      It was withdrawn on 2026-09-02 because the path it granted -- every Claude
      Code session scratchpad belonging to this uid on the host -- is
      RELOCATABLE: the harness resolves its scratch base from
      `CLAUDE_CODE_TMPDIR`, which `pinned_env/1` sets inside the per-tenant
      home. `FR-023` and `FR-016` both say relocate, never widen.

      ⚠️ If a tool call is failing on a path this would grant, the path is one
      the child derives from something other than `CLAUDE_CODE_TMPDIR`. That is
      a finding to record and stop on, not a template to add here.
      """
    end
  end

  describe "🔒 and it cannot be opened at runtime" do
    @tag subject: "Axonn.ModelAccess.Cli.Launch/application-put-env-after-boot"
    test "an Application.put_env after boot changes nothing", ctx do
      previous = Application.get_env(:axonn_model_access, DelegatedCli)

      on_exit(fn ->
        case previous do
          nil -> Application.delete_env(:axonn_model_access, DelegatedCli)
          value -> Application.put_env(:axonn_model_access, DelegatedCli, value)
        end
      end)

      Application.put_env(:axonn_model_access, DelegatedCli,
        permit_extra_subpaths: ["/tmp/anything-{uid}"]
      )

      assert Launch.permit_extra_subpaths(storage_path(ctx)) == [], """
      The permitted-extra-subpath set was read at RUNTIME.

      That is the whole failure mode this gate exists to prevent: a production
      release whose profile can be widened by an OS variable, a
      config provider, or a remote console. `Application.compile_env/3` bakes
      the value in at build time; `Application.get_env/2` and a `Mix.env()`
      check do not, and both pass every other test in this file.
      """
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/module-makes-call-mix"
    test "and the module makes no call into Mix at all", _ctx do
      # ⚠️ The third way to invert this gate, and the only one the assertions
      # above cannot see. `Mix.env() == :dev` in place of the compile-time read
      # answers `:test` under this suite, so every test in this file stays green
      # while the decision has quietly become a runtime one — and `Mix` is not
      # started in a release, so the failure surfaces first in production.
      #
      # Asked of the compiled BEAM's import table rather than of the source: a
      # regex over the file matches its own warning comment, and misses the call
      # arriving through an alias.
      # The two modules that hold a build-time gate: `Launch` (the permit
      # subpaths) and `Env` (the dev credential). The facade that delegated to
      # both is gone.
      imports =
        Enum.flat_map([Axonn.ModelAccess.Cli.Launch, Axonn.ModelAccess.Cli.Env], fn module ->
          {:ok, {^module, [imports: imports]}} =
            :beam_lib.chunks(:code.which(module), [:imports])

          imports
        end)

      assert Enum.filter(imports, fn {m, _f, _a} -> m == Mix end) == [], """
      This module calls into `Mix`. Whatever it is asking, the answer is a
      build-time fact being read at runtime — which is how the dev grant
      reaches a release, and `Mix` is not even loaded there to refuse.
      """
    end
  end

  describe "the substitution, which is the half a build can be tested on" do
    @tag subject: "Axonn.ModelAccess.Cli.Launch/uid-becomes-owner-permit-path"
    test "{uid} becomes the owner of the permit path", ctx do
      path = storage_path(ctx)
      uid = File.stat!(path).uid

      assert Launch.expand_permit_subpaths(["/tmp/claude-{uid}"], path) ==
               ["/tmp/claude-#{uid}"]
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/uid-derived-path-never-assumed"
    test "the uid is derived from the path, never assumed", ctx do
      # For the test above on the one host where it matters most.
      path = storage_path(ctx)
      [expanded] = Launch.expand_permit_subpaths(["{uid}"], path)

      assert expanded == to_string(File.stat!(path).uid)
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/template-placeholder-passed-through-untouched"
    test "a template with no placeholder is passed through untouched", ctx do
      assert Launch.expand_permit_subpaths(["/var/scratch"], storage_path(ctx)) ==
               ["/var/scratch"]
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/empty-template-list-never-stats"
    test "an empty template list never stats the path at all" do
      # The default build's only branch, asserted on a path that does not exist:
      # `File.stat!/1` would raise, so a passing call proves it was not made.
      assert Launch.expand_permit_subpaths([], "/no/such/directory/anywhere") == []
    end
  end

  describe "the two confine call sites cannot drift" do
    @tag subject: "Axonn.ModelAccess.Cli.Launch/pre-flight-launch-build-same"
    test "the pre-flight and the launch build the same options", ctx do
      path = storage_path(ctx)

      # ⚠️ `model-access/FR-022` added the host's toolchain to this list, and
      # this assertion was widened by exactly that one term.
      assert Launch.confinement_opts(path) == [
               permit_path: path,
               permit_extra_subpaths:
                 Launch.permit_extra_subpaths(path) ++
                   Launch.toolchain_grants(
                     path,
                     Launch.toolchain_candidates()
                   )
             ]
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/dev-grant-itself-still-withdrawn"
    test "and the dev grant itself is still withdrawn", ctx do
      # The half of the assertion above that `FR-022` must not be allowed to
      # hide: whatever the toolchain adds, the withdrawn `config/dev.exs`
      # template adds nothing. `model-access/FR-016` stands -- the remedy for a
      # path the child WRITES is relocation, never widening.
      assert Launch.permit_extra_subpaths(storage_path(ctx)) == []
    end
  end

  describe "🔒 the credential channel is closed on this build" do
    @tag subject: "Axonn.ModelAccess.Cli.Launch/credential-offered-harness"
    test "no credential is offered to the harness" do
      # ⚠️ Non-vacuous only because the names this build would use, if it had
      # any, are exported below. Without that the assertion passes on an empty
      # env whichever way the gate is turned.
      System.put_env(
        "ANTHROPIC_API_KEY",
        "fake-key-not-a-real-key-#{System.unique_integer([:positive])}"
      )

      on_exit(fn -> System.delete_env("ANTHROPIC_API_KEY") end)

      assert Env.dev_credential_env() == [], """
      This build hands the delegated CLI a credential out of the env.

      Only `config/dev.exs` may set `:dev_credential_env`. A value here means
      it has been set for the test build too -- and the variable it names is
      one whose value is a live secret on a developer's machine.
      """
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/application-put-env-after-boot-opens"
    test "an Application.put_env after boot opens nothing" do
      previous = Application.get_env(:axonn_model_access, DelegatedCli)

      on_exit(fn ->
        System.delete_env("ANTHROPIC_API_KEY")

        case previous do
          nil -> Application.delete_env(:axonn_model_access, DelegatedCli)
          value -> Application.put_env(:axonn_model_access, DelegatedCli, value)
        end
      end)

      System.put_env("ANTHROPIC_API_KEY", "fake-key-not-a-real-key")

      Application.put_env(:axonn_model_access, DelegatedCli,
        dev_credential_env: ["ANTHROPIC_API_KEY"]
      )

      assert Env.dev_credential_env() == [], """
      The credential channel was opened at RUNTIME.

      That is the failure mode this gate exists to prevent: a release that
      starts spending against whatever key happens to be exported in the
      env it was launched from. `Application.compile_env/3` bakes the
      names in at build time; `Application.get_env/2` does not, and passes
      every other test in this file.
      """
    end
  end

  describe "reading the env, which is the half a build can be tested on" do
    setup do
      on_exit(fn -> Enum.each(~w(AXONN_TEST_CRED_A AXONN_TEST_CRED_B), &System.delete_env/1) end)
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/named-variable-travels-name-value"
    test "a named variable travels as a {name, value} pair" do
      System.put_env("AXONN_TEST_CRED_A", "value-a")

      assert Env.dev_credential_env(["AXONN_TEST_CRED_A"]) ==
               [{"AXONN_TEST_CRED_A", "value-a"}]
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/unset-variable-dropped-rather-passed"
    test "an unset variable is dropped rather than passed as nil" do
      assert Env.dev_credential_env(["AXONN_TEST_CRED_A"]) == []
    end

    # ⚠️ Not tidiness. `invocation_env/2` already clears every variable it is not
    # given, so an exported-but-empty name is the difference between "no
    # credential" and "a credential that fails" -- and `harness_failure/2` gives
    # those two different remedies.
    @tag subject: "Axonn.ModelAccess.Cli.Launch/empty-variable-dropped-passed-empty"
    test "an empty variable is dropped, not passed as an empty credential" do
      System.put_env("AXONN_TEST_CRED_A", "")

      assert Env.dev_credential_env(["AXONN_TEST_CRED_A"]) == []
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/names-read-order-set-ones"
    test "names are read in order and the set ones survive" do
      System.put_env("AXONN_TEST_CRED_B", "value-b")

      assert Env.dev_credential_env(~w(AXONN_TEST_CRED_A AXONN_TEST_CRED_B)) ==
               [{"AXONN_TEST_CRED_B", "value-b"}]
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/empty-name-list-never-reads"
    test "an empty name list never reads the env at all" do
      System.put_env("AXONN_TEST_CRED_A", "value-a")

      assert Env.dev_credential_env([]) == []
    end
  end

  describe "the caller outranks the build" do
    # ⚠️ THE DIRECTION IS THE TEST. A merge written the other way round is
    # invisible on a build where `dev_credential_env/0` is empty -- which is
    # every build but `:dev` -- so it would ship, and the first symptom would be
    # one invocation spending against a credential its caller did not choose.
    @tag subject: "Axonn.ModelAccess.Cli.Launch/caller-value-name-build-also"
    test "a caller's value for a name the build also supplies is kept" do
      merged =
        Env.merge_credentials(
          [{"ANTHROPIC_API_KEY", "from-caller"}],
          [{"ANTHROPIC_API_KEY", "from-build"}]
        )

      assert merged == [{"ANTHROPIC_API_KEY", "from-caller"}]
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/build-value-caller-name-appended"
    test "a build value the caller did not name is appended" do
      merged =
        Env.merge_credentials(
          [{"OTHER", "from-caller"}],
          [{"ANTHROPIC_API_KEY", "from-build"}]
        )

      assert merged == [{"OTHER", "from-caller"}, {"ANTHROPIC_API_KEY", "from-build"}]
    end

    @tag subject: "Axonn.ModelAccess.Cli.Launch/empty-build-list-leaves-caller"
    test "an empty build list leaves the caller's list exactly as it was" do
      caller = [{"ANTHROPIC_API_KEY", "from-caller"}]

      assert Env.merge_credentials(caller, []) == caller
    end
  end
end
