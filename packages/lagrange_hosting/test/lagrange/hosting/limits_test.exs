defmodule Lagrange.Hosting.LimitsTest do
  @moduledoc """
  Where a sandbox's resource ceilings come from.

  ## What is actually being graded

  Not that `Lagrange.Hosting.Provision.limits/1` reads a keyword. The failure this
  covers is the one it was written for: `ExSandbox.Hardening.Linux` refuses a
  launch whose cpu, memory or disk limit is `nil` with `:invalid_limits`, and
  every environment this platform builds answered `nil` for all three, because
  `AshSandbox.EnvironmentTemplate` declares no limit attributes and nothing
  writes one. MEASURED 2026-09-19 on production, whose stack is `beam`: every
  provision refused, and a person saw "The sandbox could not be started. Nothing
  was left running."

  ⚠️ **The environment here carries no limit keys, and that is the whole
  point.** `Lagrange.Hosting.ServicePortTest`'s fixture supplies all three, which
  is why a suite full of provisioning tests stayed green against a platform
  where no provision could succeed. A fixture more complete than the thing it
  stands for grades nothing.

  Development never reproduced it: `ExSandbox.Mechanism.Docker` reads a `nil`
  memory limit as "pass no `--memory` flag" and launches happily. So the
  assertion that matters is made against what the *mechanism* was handed, not
  against what a Docker run happened to tolerate.
  """
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  # guards: f01589c33, a hardened launch is refused because every sandbox limit is nil

  # `Lagrange.Hosting.DataStore` issues `CREATE DATABASE` outside the sandbox
  # transaction, so everything the saga writes commits.
  @moduletag :machine_global
  @moduletag shares: [:pg_cluster]

  alias Lagrange.Hosting.Provision

  defmodule RecordingMechanism do
    @moduledoc false
    @behaviour ExSandbox.Mechanism

    def start_link, do: Agent.start_link(fn -> nil end, name: __MODULE__)

    @doc "The `ExSandbox.Sandbox` the platform actually handed the mechanism."
    def last_sandbox, do: Agent.get(__MODULE__, & &1)

    @impl true
    def required_capabilities, do: []

    @impl true
    def provision(sandbox) do
      Agent.update(__MODULE__, fn _ -> sandbox end)
      {:ok, %{sandbox | mechanism_ref: "mech-" <> sandbox.id}}
    end

    @impl true
    def start(sandbox), do: {:ok, sandbox}
    @impl true
    def stop(sandbox), do: {:ok, sandbox}
    @impl true
    def destroy(_sandbox), do: :ok
    @impl true
    def status(_sandbox), do: {:ok, :provisioned}
    @impl true
    def list_running, do: {:ok, []}
    @impl true
    def usage(_sandbox), do: {:ok, %{}}

    @impl true
    def execute(_sandbox, {_cmd, _args}, _opts \\ []),
      do: {:error, {:could_not_run, :not_supported}}
  end

  setup do
    with_config(:lagrange_hosting, sandbox_mechanisms: %{recording: RecordingMechanism})
    start_supervised!(%{id: RecordingMechanism, start: {RecordingMechanism, :start_link, []}})
    :ok
  end

  # The environment as the platform actually builds one: no limit keys.
  defp environment(overrides \\ %{}) do
    Map.merge(
      %{
        id: Ash.UUID.generate(),
        project_id: Ash.UUID.generate(),
        owner_ref: "owner-#{System.unique_integer([:positive])}",
        target_stack: :recording,
        template_name: "conformance-template"
      },
      overrides
    )
  end

  describe "an environment that names no ceilings still runs under ones somebody chose" do
    @tag subject: "Lagrange.Hosting.Provision/mechanism-handed-all-three-none-them-nil"
    test "🔒 the mechanism is handed all three, and none of them is nil" do
      with_config(:lagrange_hosting,
        sandbox_limits: %{
          cpu_limit: 2000,
          memory_limit_mb: 1536,
          disk_quota_mb: 4096
        }
      )

      assert {:ok, _record} = Provision.run(environment())

      handed = RecordingMechanism.last_sandbox()

      assert handed.cpu_limit == 2000
      assert handed.memory_limit_mb == 1536
      assert handed.disk_quota_mb == 4096

      refute is_nil(handed.cpu_limit) or is_nil(handed.memory_limit_mb) or
               is_nil(handed.disk_quota_mb),
             """
             The hardening the production mechanism applies refuses a launch on
             any one of these being nil, which is what production did on every
             build. A mechanism that tolerates nil -- Docker -- is not evidence
             that the value arrived. The module is named in the moduledoc rather
             than here on purpose: `Axonn.LibraryBoundaryTest` strips doc
             heredocs and reads every other one, and a private library module
             named in an assertion string is a reference by its rules.
             """
    end

    @tag subject: "Lagrange.Hosting.Provision/row-records-what-mechanism-was-told-something"
    test "🔒 the row records what the mechanism was told, not something beside it" do
      with_config(:lagrange_hosting,
        sandbox_limits: %{
          cpu_limit: 2000,
          memory_limit_mb: 1536,
          disk_quota_mb: 4096
        }
      )

      assert {:ok, record} = Provision.run(environment())

      handed = RecordingMechanism.last_sandbox()

      assert record.cpu_limit == handed.cpu_limit
      assert record.memory_limit_mb == handed.memory_limit_mb

      assert record.disk_quota_mb == handed.disk_quota_mb,
             """
             The two sites were independent `Map.get/2` triples. They agreed
             only by coincidence, and a row saying one thing while a cgroup
             enforces another is a sandbox nobody can reason about afterwards.
             """
    end
  end

  describe "the resolution itself" do
    @tag subject: "Lagrange.Hosting.Provision/ceiling-carried-environment-wins-over-configured"
    test "a ceiling carried by the environment wins over the configured one" do
      with_config(:lagrange_hosting,
        sandbox_limits: %{
          cpu_limit: 2000,
          memory_limit_mb: 1536,
          disk_quota_mb: 4096
        }
      )

      assert Provision.limits(%{memory_limit_mb: 256}) == %{
               cpu_limit: 2000,
               memory_limit_mb: 256,
               disk_quota_mb: 4096
             }
    end

    @tag subject: "Lagrange.Hosting.Provision/nothing-configured-resolves-nil-rather-than-number"
    test "nothing configured resolves to nil rather than to a number nobody chose" do
      with_config(:lagrange_hosting, sandbox_limits: %{})

      assert Provision.limits(%{}) == %{
               cpu_limit: nil,
               memory_limit_mb: nil,
               disk_quota_mb: nil
             }
    end
  end
end
