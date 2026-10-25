defmodule Axonn.Engine.Roles.Model.Delegated.UntieredLaunchTest do
  @moduledoc """
  The agent CLI is not launched by an automated run (`:integration_cli`).

  ## ⚠️ Why this is graded at the launch and not by a tag list

  MEASURED 2026-09-15: `mix test --only playwright --exclude integration_cli`
  started the real binary and spent about five minutes of agent-CLI budget.
  ExUnit's `include` beats `exclude` per test, and every browser module carries
  `:playwright` through the app's browser case -- including the two also tagged
  `:integration_cli`. The `--exclude` narrowed nothing, and no arrangement of
  tags can: a module tagged into an included tier is un-excludable.

  So the constraint is stated where it can be enforced -- at
  `Axonn.ModelAccess.Cli`'s spawn -- and this module is what
  holds it there.

  ## ⚠️ Non-vacuity

  The refusal is narrowed to the DEFAULT command, because
  `delegated_cli_driver_test.exs` launches a shell script through the same
  `launch/4` on purpose. Both halves are graded here: the real command refused,
  a substituted one still launched. A gate that refused everything would pass
  the first test and fail the second.
  """
  # keep:needs-lib-seam -- swaps (dynamic:key)
  # Sync: app_env -- `put_config/2` swaps the storage root and the CLI command, which are global.
  use ExUnit.Case, async: false
  import Axonn.ModelAccess.TestSupport.Config, only: [put_config: 2]
  # guards: the real agent CLI does not launch in a test run without its tier

  alias Axonn.ModelAccess.Cli
  alias Axonn.ModelAccess.Backend.DelegatedCli
  alias Axonn.Storage.Filesystem

  # The refusal exists only while the tier is off. With the switch on, a run
  # here would launch the binary this module exists to keep unlaunched.
  if System.get_env("AXONN_INTEGRATION_CLI") == "1" do
    @moduletag skip: "AXONN_INTEGRATION_CLI=1: the tier is on and the refusal is lifted"
  end

  setup do
    root =
      Path.join([
        System.tmp_dir!(),
        "untiered-launch",
        "root-#{System.unique_integer([:positive])}"
      ])

    File.mkdir_p!(root)
    on_exit(fn -> File.rm_rf(root) end)

    put_config(Filesystem, root: root)

    n = System.unique_integer([:positive])

    {:ok,
     attribution: %{
       tenant_ref: "tenant-#{n}",
       run_ref: "run-#{n}",
       environment_ref: "env-#{n}",
       interaction_ref: "stage-#{n}:plan"
     }}
  end

  # ⚠️ The credential is what makes this test reach the spawn at all.
  # `refuse_unavailable/1` answers `{:error, {:unavailable, _}}` for the default
  # command with no credential, before anything is launched -- so without an
  # `:env` here the invocation never gets as far as the gate and this test would
  # pass for the wrong reason. The value is a literal because nothing
  # authenticates with it: the launch is refused a step later.
  @credential [{"CLAUDE_CODE_OAUTH_TOKEN", "not-a-real-token"}]

  @tag subject: "Axonn.ModelAccess.Cli/real-agent-cli-refused-when"
  test "🔒 the real agent CLI is refused when the tier is off", ctx do
    assert_raise RuntimeError, ~r/AXONN_INTEGRATION_CLI/, fn ->
      Cli.invoke("go", paths(ctx.attribution), env: @credential, deadline_ms: 5_000)
    end
  end

  # ⚠️ The ordering this locks was broken once, by this gate's first
  # version. MEASURED 2026-09-15: called at the top of `launch/4` it raised for
  # three tests of `Axonn.ModelAccess.UnauthenticatedAvailabilityTest`, which
  # ask for exactly this -- a pre-launch refusal, reportable and meterable --
  # and got a harness exception instead. A refusal that never reaches the binary
  # is not an untiered launch.
  @tag subject: "Axonn.ModelAccess.Cli/refusal-never-reaches-binary-still"
  test "🔒 a refusal that never reaches the binary is still a refusal", ctx do
    assert {:error, {:unavailable, _availability}} =
             Cli.invoke("go", paths(ctx.attribution), deadline_ms: 5_000)
  end

  @tag subject: "Axonn.ModelAccess.Backend/substituted-binary-still-launches-so"
  test "🔒 a substituted binary still launches, so the gate is not a blanket refusal", ctx do
    fake_cli!(~S"""
    printf '{"type":"result","subtype":"success","result":"ok"}\n'
    """)

    assert {:ok, %{text: "ok"}} = Cli.invoke("go", paths(ctx.attribution), deadline_ms: 20_000)
  end

  defp fake_cli!(body) do
    dir =
      Path.join([
        System.tmp_dir!(),
        "untiered-launch",
        "cli-#{System.unique_integer([:positive])}"
      ])

    File.mkdir_p!(dir)
    path = Path.join(dir, "fake-cli")
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
    on_exit(fn -> File.rm_rf(dir) end)

    put_config(DelegatedCli, command: path)

    path
  end

  defp paths(attribution) do
    {:ok, storage_path} = Filesystem.run_path(attribution)
    {:ok, cwd} = Filesystem.ensure_workspace(attribution)
    %{storage_path: storage_path, cwd: cwd}
  end
end
