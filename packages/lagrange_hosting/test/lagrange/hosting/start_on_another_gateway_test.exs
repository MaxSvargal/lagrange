defmodule Lagrange.Hosting.StartOnAnotherGatewayTest do
  @moduledoc """
  A stopped sandbox placed on a gateway that never ran it is launched there
  afresh, and a start another gateway refuses for a sandbox it knows still fails.
  """
  use Lagrange.Platform.DataCase, async: true

  import ExUnit.CaptureLog
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.Lifecycle
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism

  setup do
    stack = Mechanism.install(:healthy, stack: :another_gateway)

    with_config(:lagrange_hosting, [
      {Placements,
       mechanisms: [Mechanism],
       pressure_limit: nil,
       launch_limit: nil,
       local_memory_mb: 2048,
       admission_wait_ms: 0}
    ])

    capture_log(fn -> :ok = Placements.register_local() end)

    record =
      SandboxRecord
      |> Ash.Changeset.for_create(
        :provision,
        %{
          id: Ash.UUID.generate(),
          owner_ref: Ash.UUID.generate(),
          environment_ref: Ash.UUID.generate(),
          template_ref: "conformance-template",
          mechanism: stack,
          memory_limit_mb: 512
        },
        authorize?: false
      )
      |> Ash.create!()

    {:ok, record: record}
  end

  test "a gateway that never ran the sandbox launches it", %{record: record} do
    Mechanism.fail_next(:start)

    assert {:ok, %{state: :running}} = capture_start(record)
    assert %ExSandbox.Sandbox{id: id} = Mechanism.last(:provision)
    assert id == record.id
  end

  test "a gateway that knows the sandbox and refuses its start fails it", %{record: record} do
    Mechanism.set_status(Mechanism.sandbox(id: record.id), :stopped)
    Mechanism.fail_next(:start)

    assert {:error, :mechanism_error} = capture_start(record)
    assert Mechanism.last(:provision) == nil
  end

  defp capture_start(record) do
    {result, _log} = with_log(fn -> Lifecycle.start_sandbox(record) end)
    result
  end
end
