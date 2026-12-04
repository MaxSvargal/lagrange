defmodule Lagrange.Hosting.GatewayAdoptTest do
  @moduledoc "A gateway switch moves the platform's running sandboxes to the gateway (`deployment/FR-225`)."
  use Lagrange.Platform.DataCase, async: true

  import ExUnit.CaptureLog
  import LagrangeTestKit.Config, only: [with_config: 2]

  require Ash.Query

  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Extension
  alias Lagrange.Hosting.Interface
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Platform.TestSupport.Generators.Tenancy

  @socket "/run/user/1001/ex-sandbox/gateway.sock"

  setup do
    stack = Mechanism.install(:healthy, stack: :adopted)
    with_config(:ex_sandbox, gateway_client: [])

    with_config(:lagrange_hosting, [
      {Placements,
       mechanisms: [Mechanism],
       pressure_limit: nil,
       launch_limit: nil,
       local_memory_mb: 4096,
       admission_wait_ms: 0}
    ])

    capture_log(fn -> :ok = Placements.register_local() end)
    tenant = Tenancy.active_tenant()
    records = for name <- ~w(a b c), do: running(stack, tenant, name)
    {:ok, records: records}
  end

  describe "deployment/FR-225/S1" do
    @describetag scenario: "deployment/FR-225/S1"

    @tag subject: "deployment/FR-225/S1"
    test "three platform-launched sandboxes all run through the started gateway", ctx do
      test = self()

      report =
        Extension.adopt_gateway(@socket,
          from: Mechanism,
          start_client: fn socket ->
            send(test, {:client, socket})
            :ok
          end,
          request: relaunch(test, fn _record -> true end),
          start_timeout_ms: 2_000,
          poll_ms: 10
        )

      assert_received {:client, @socket}
      assert %{moved: 3, found: 3, unmoved: [], summary: "moved 3 of 3"} = report

      for record <- ctx.records do
        environment = record.environment_ref
        assert_received {:owed, ^environment, opts}
        assert opts[:owed]

        assert Enum.filter(Mechanism.calls(record.id), &(&1 in [:stop, :start])) == [
                 :stop,
                 :start
               ]

        assert reload(record).state == :running
      end
    end
  end

  describe "deployment/FR-225/S2" do
    @describetag scenario: "deployment/FR-225/S2"

    @tag subject: "deployment/FR-225/S2"
    test "a sandbox whose start fails under the gateway is named and not counted", ctx do
      [_a, b, _c] = ctx.records
      test = self()

      {report, _log} =
        with_log(fn ->
          Extension.adopt_gateway(@socket,
            from: Mechanism,
            start_client: fn _socket -> :ok end,
            request: relaunch(test, &(&1.id != b.id)),
            start_timeout_ms: 200,
            poll_ms: 10
          )
        end)

      assert %{moved: 2, found: 3, unmoved: [unmoved]} = report
      assert unmoved == b.id
      assert report.summary == "moved 2 of 3; not moved: #{b.id}"
      refute reload(b).state == :running
    end
  end

  test "a sandbox already on the gateway is not counted or touched", ctx do
    with_config(:ex_sandbox, gateway_client: [socket_path: @socket])

    report =
      Extension.adopt_gateway(@socket,
        from: Mechanism,
        start_client: fn _socket -> :ok end,
        request: fn _environment, _opts -> flunk("nothing is owed") end
      )

    assert %{moved: 0, found: 0, summary: "moved 0 of 0"} = report
    for record <- ctx.records, do: refute(:stop in Mechanism.calls(record.id))
  end

  # The gateway's start: the repair an owed start's job runs, or a held start that never
  # leaves `starting`, as a start that fails under the gateway does.
  defp relaunch(test, starts?) do
    fn environment, opts ->
      send(test, {:owed, environment, opts})

      record =
        SandboxRecord
        |> Ash.Query.filter(environment_ref == ^environment)
        |> Ash.read_one!(authorize?: false)

      if starts?.(record), do: {:ok, _running} = Interface.repair_sandbox(record)
      {:ok, nil}
    end
  end

  defp running(stack, tenant, name) do
    project =
      Ash.create!(Project, %{owner_ref: tenant.id, name: "site-#{name}"},
        action: :create,
        authorize?: false
      )

    environment =
      Ash.create!(
        Environment,
        %{
          project_id: project.id,
          name: "live",
          target_stack: :elixir,
          template_name: "elixir",
          purpose: :production
        },
        action: :create,
        authorize?: false
      )

    record =
      Ash.create!(
        SandboxRecord,
        %{
          id: Ash.UUID.generate(),
          owner_ref: environment.owner_ref,
          environment_ref: environment.id,
          template_ref: "conformance-template",
          mechanism: stack,
          memory_limit_mb: 512
        },
        action: :provision,
        authorize?: false
      )

    Mechanism.set_status(record, :running)
    Ash.update!(record, %{address: "127.0.0.1:4000"}, action: :mark_running, authorize?: false)
  end

  defp reload(record), do: Ash.get!(SandboxRecord, record.id, authorize?: false)
end
