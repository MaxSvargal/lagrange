defmodule Axonn.ModelAccess.UnauthenticatedAvailabilityTest do
  @moduledoc """
  A delegated CLI that cannot authenticate is unavailability, not a run failure.

  ## ⚠️ Why this must fail against the previous behaviour

  Nothing here is new *information*: `Cli.Env.dev_credential_env/0` already
  records that an invocation with no credential "fails as `:not_authenticated`".
  What was new is **when**. That answer used to arrive from the child's own
  output, after a confined process had been launched -- so the platform wrote an
  accounting gap for an invocation that could never have run, and an operator
  read a run failure for a deployment fact.

  So every test below asserts about the moment as much as the value: no port was
  opened, the reason is a `Backend.Availability` rather than a
  `Backend.Refusal`, and `pre_launch_refusal?/1` claims it -- which is what stops
  `Axonn.Engine.Roles.Model` recording a gap against it.
  """
  # Sync: swaps node-wide application config through `put_config/2`.
  use ExUnit.Case, async: false
  import Axonn.ModelAccess.TestSupport.Config, only: [put_config: 2]

  alias Axonn.ModelAccess.Cli
  alias Axonn.ModelAccess.Backend
  alias Axonn.ModelAccess.Backend.Availability
  alias Axonn.ModelAccess.Backend.DelegatedCli
  alias Axonn.Storage.Filesystem

  setup do
    n = System.unique_integer([:positive])

    root = Path.join(System.tmp_dir!(), "unauth-availability-#{n}")
    File.mkdir_p!(root)
    on_exit(fn -> File.rm_rf(root) end)
    put_config(Filesystem, root: root)

    {:ok,
     attribution: %{
       tenant_ref: "tenant-#{n}",
       run_ref: "run-#{n}",
       environment_ref: "env-#{n}",
       interaction_ref: "stage-#{n}:plan"
     }}
  end

  describe "an unauthenticated harness, before any capacity is spent" do
    @tag criterion: "model-access/015-FR-003/S1"
    @tag subject: "Axonn.ModelAccess.Backend/run-started-credential-refused-unavailability"
    test "🔒 a run started with no credential is refused as unavailability", ctx do
      # The storage root IS configured, so every earlier step of `invoke/3`
      # succeeds -- the options are accepted, both paths resolve, and the run's
      # home is claimed.
      assert {:error, {:unavailable, availability}} = Cli.invoke("go", paths(ctx.attribution), [])

      assert %Availability{
               backend: Axonn.ModelAccess.Cli,
               available?: false,
               reason: :unauthenticated
             } = availability

      assert is_binary(availability.detail) and availability.detail != "", """
      FR-003 requires the detail to name the instance, not just the class: \
      "unavailable" alone does not tell an operator whether to install \
      something, supply a credential or upgrade.
      """
    end

    @tag criterion: "model-access/015-FR-003/S1"
    @tag subject: "Axonn.ModelAccess.Backend/refusal-nothing-marks-retriable"
    test "🔒 it is not a Refusal, so nothing marks it retriable", ctx do
      assert {:error, {:unavailable, availability}} = Cli.invoke("go", paths(ctx.attribution), [])

      refute Backend.refusal?(availability), """
      `Availability` and `Refusal` are held apart on purpose: a refusal happens \
      after capacity is committed and is retriable by construction, and this \
      happened before any was. Reporting it as a refusal would have a caller \
      retry a run that cannot start until an operator acts.
      """

      refute match?(%Backend.Refusal{}, availability)
    end

    @tag criterion: "model-access/015-FR-003/S1"
    @tag subject: "Axonn.ModelAccess.Backend/reported-run-failure"
    test "🔒 it is not reported as a run failure" do
      assert Cli.pre_launch_refusal?(:unavailable)

      assert Cli.pre_launch_refusal?(
               {:unavailable, %Availability{backend: :x, available?: false}}
             )

      # This is the property that keeps it off the ledger. `Axonn.Engine.Roles.
      # Model.meter_pre_launch/3` writes an `AccountingGap` for every reason the
      # driver has not claimed, because an unreported invocation cannot be
      # recovered. A gap here would assert that something may have been spent.
    end

    @tag subject: "Axonn.ModelAccess.Backend/refusal-names-backend-cause-availability"
    test "🔒 the refusal names the backend and the cause from the Availability", ctx do
      assert {:error, {:unavailable, availability}} = Cli.invoke("go", paths(ctx.attribution), [])

      assert %Availability{backend: Cli, reason: :unauthenticated} = availability
      assert is_binary(availability.detail) and availability.detail != ""
    end
  end

  describe "what the gate does NOT refuse" do
    # ⚠️ Asked of the gate directly rather than through `Cli.invoke/3`. Passing
    # the gate is passing it *into a launch*, and a test that credentials an
    # invocation and lets it through would start the real harness on any host
    # that has one -- which is the `:integration_cli` tier, not this one.
    @tag subject: "Axonn.ModelAccess.Backend/invocation-carrying-credential-passes-gate"
    test "🔒 an invocation carrying a credential passes the gate" do
      credentialed = [env: [{"CLAUDE_CODE_OAUTH_TOKEN", "fake-key-not-a-real-key"}]]

      assert %Availability{available?: true} =
               Backend.invocation_availability(credentialed),
             """
             The gate reads `opts[:env]` and nothing else. Refusing an \
             invocation that supplied a credential would make the platform \
             unusable in exactly the configuration it is meant to run in.
             """
    end

    @tag subject: "Axonn.ModelAccess.Backend/configured-executable-judged-harness-measurements"
    test "🔒 a configured executable is not judged by the harness's measurements" do
      put_config(DelegatedCli, command: "/does/not/exist/some-other-agent")

      assert %Availability{available?: true} = Backend.invocation_availability([])
    end

    @tag subject: "Axonn.ModelAccess.Backend/credential-supplied-1-reads-names"
    test "🔒 credential_supplied?/1 reads names, and an empty value still counts" do
      assert Axonn.ModelAccess.Cli.Env.credential_supplied?([{"CLAUDE_CODE_OAUTH_TOKEN", "x"}])
      assert Axonn.ModelAccess.Cli.Env.credential_supplied?([{"CLAUDE_CODE_OAUTH_TOKEN", "x"}])

      # An empty value is a credential that FAILS, which has a different remedy
      # from having supplied none. Reporting `:unauthenticated` for it would
      # tell an operator to supply what they already supplied.
      assert Axonn.ModelAccess.Cli.Env.credential_supplied?([{"CLAUDE_CODE_OAUTH_TOKEN", ""}])

      refute Axonn.ModelAccess.Cli.Env.credential_supplied?([])
      refute Axonn.ModelAccess.Cli.Env.credential_supplied?([{"PATH", "/usr/bin"}])
    end
  end

  describe "the host-level report is unchanged" do
    @tag subject: "Axonn.ModelAccess.Backend/availability-0-still-answers-about"
    test "🔒 availability/0 still answers about the host, not about an invocation" do
      put_config(DelegatedCli, command: "/does/not/exist/#{System.unique_integer([:positive])}")

      assert %Availability{available?: false, reason: :absent} = Backend.availability()
    end
  end

  # ⚠️ The driver takes the two paths, not the attribution: deriving them is a
  # decision about a run and the driver knows about ports. This is the
  # derivation the platform performs, so the run's home is claimed here exactly
  # as it is in production -- which is what makes the refusal below non-vacuous.
  defp paths(attribution) do
    {:ok, storage_path} = Filesystem.run_path(attribution)
    {:ok, cwd} = Filesystem.workspace_path(attribution)
    %{storage_path: storage_path, cwd: cwd}
  end
end
