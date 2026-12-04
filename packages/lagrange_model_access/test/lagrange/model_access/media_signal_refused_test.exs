defmodule Lagrange.ModelAccess.MediaSignalRefusedTest do
  @moduledoc "`engine/FR-594/S2`: a media job whose run refuses its signal for another reason is told."
  # Sync: node_global -- a telemetry handler hears every process.
  use Lagrange.Engine.Test.DataCase, async: false

  import Ecto.Query, only: [from: 2]
  import ExUnit.CaptureLog

  alias Lagrange.ModelAccess.Media
  alias Lagrange.ModelAccess.TestSupport.Media, as: M
  alias Lagrange.Platform.TestRepo, as: Repo
  alias LagrangeMedia.Providers.Fake

  @moduletag given: [:tenant, :scope]
  @event [:lagrange, :engine, :signal, :refused]

  setup %{tenant: tenant} do
    {_store, objects} = M.objects()

    LagrangeTestKit.Config.with_config(:lagrange_model_access, %{
      Media => [routes: %{video: {Fake, []}}, objects: objects]
    })

    test = self()
    handler = "media-signal-refused-#{inspect(test)}"

    :telemetry.attach(
      handler,
      @event,
      fn _event, measure, meta, _ -> send(test, {:refused, measure, meta}) end,
      nil
    )

    on_exit(fn -> :telemetry.detach(handler) end)
    %{project: M.project(tenant)}
  end

  # In SQL: no action points a job at a run that does not exist.
  defp point!(job, run_id) do
    Repo.update_all(
      from(j in "media_jobs", where: j.id == type(^job.id, :binary_id)),
      set: [run_id: Ecto.UUID.dump!(run_id)]
    )

    Ash.get!(Lagrange.ModelAccess.MediaJob, job.id, tenant: job.tenant_id, authorize?: false)
  end

  @tag scenario: "engine/FR-594/S2"
  test "a job whose run is not found is a warning naming the job, the run and the reason",
       ctx do
    {:ok, {:submitted, job}} =
      Media.request(:video, %{prompt: "a long take", size: 2048},
        tenant_id: ctx.tenant.id,
        project_id: ctx.project.id
      )

    run_id = Ash.UUID.generate()
    job = point!(job, run_id)

    log = capture_log(fn -> assert {:ok, _} = Media.finish(job, {:failed, :boom}) end)

    assert log =~ "[warning]"
    assert log =~ "media job #{job.id}"
    assert log =~ run_id
    assert_received {:refused, %{count: 1}, %{sender: "media job " <> _, run_id: ^run_id}}
    refute_received {:refused, _, _}
  end
end
