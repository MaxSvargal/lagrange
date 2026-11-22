defmodule Lagrange.Hosting.Test.GeneratorsTest do
  @moduledoc "`testing/FR-1466`: the hosting kit's release, slice and running-sandbox builders."
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.Hosting.Beam.Slice
  alias Lagrange.Hosting.Sandboxes
  alias Lagrange.Hosting.Test.{Generators, Mechanism}
  alias Lagrange.Hosting.Workers.ReleaseSweep

  @tag scenario: "testing/FR-1466/S1", given: [:environment]
  test "a release retried an hour ahead is released by the sweep once made due", %{
    scope: scope,
    environment: environment
  } do
    with_config(:lagrange_hosting, [{Sandboxes, impl: Sandboxes.Fake}])
    holder = Ecto.UUID.generate()
    ref = "sbx-" <> Ecto.UUID.generate()

    Lagrange.Hosting.attach!(holder, %{environment_id: environment.id}, scope: scope)

    {:ok, _} =
      Lagrange.Hosting.record_sandbox(holder, %{sandbox_ref: ref, provisioned?: true},
        scope: scope
      )

    Lagrange.Hosting.detach!(holder, scope: scope)

    {:ok, attachment} = Lagrange.Hosting.Attachments.attachment(holder, authorize?: false)

    Ash.update!(
      attachment,
      %{release_attempts: 1, release_retry_at: DateTime.add(DateTime.utc_now(), 3600)},
      action: :note_release_failure,
      authorize?: false
    )

    refute holder in ReleaseSweep.due_holder_refs()

    assert %Lagrange.Hosting.Attachment{holder_ref: ^holder} =
             Generators.expire_release_retry(holder)

    :ok = ReleaseSweep.perform(%Oban.Job{})

    refute Sandboxes.running?(ref)

    assert {:ok, %{released_at: %DateTime{}}} =
             Lagrange.Hosting.Attachments.attachment(holder, authorize?: false)
  end

  for max_mb <- [512, 2048] do
    @tag scenario: "testing/FR-1466/S2"
    test "a slice of #{max_mb} MB is the calling test's own", %{tmp_dir: tmp_dir} do
      Generators.slice(Path.join(tmp_dir, "slice"), unquote(max_mb))

      assert {:ok, reading} = Slice.read(%{launch_target: nil, memory_total_mb: 0})
      assert Slice.total_bytes(reading) == unquote(max_mb) * 1024 * 1024
    end
  end

  @tag scenario: "testing/FR-1466/S3", given: [:environment]
  @tag :machine_global
  @tag shares: [:pg_cluster]
  test "a running sandbox is destroyed after the test exits", %{environment: environment} do
    Mechanism.install()
    test_pid = self()

    LagrangeTestKit.Config.on_exit(fn ->
      refute Process.alive?(test_pid)
      calls = Mechanism.calls()
      provisioned = for {:provision, sandbox} <- calls, do: sandbox.id
      destroyed = for {:destroy, sandbox} <- calls, do: sandbox.id

      assert [_] = provisioned
      assert destroyed == provisioned
    end)

    record = Generators.running_sandbox(environment, [])

    assert record.state == :running
    refute :destroy in Mechanism.calls(record.id)
  end
end
