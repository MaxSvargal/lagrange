defmodule Lagrange.Promoted.GenerateMediaThroughModelAccess.MediaWebhookTest do
  @moduledoc """
  Promoted out of the archived change generate-media-through-model-access.

  `model-access/FR-047/S1` -- a forged webhook changes nothing.
  `model-access/FR-047/S2` -- a duplicate webhook completes the job once.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  import ExUnit.CaptureLog
  require Ash.Query

  alias Lagrange.ModelAccess.Media
  alias Lagrange.ModelAccess.TestSupport.Media, as: M
  alias Lagrange.Resource.Effects.Testing
  alias Lagrange.Webhooks.Inbound
  alias LagrangeMedia.Providers.Fake

  @secret "media-webhook-secret"

  @moduletag given: [:tenant, :scope]
  setup %{tenant: tenant} do
    {store, objects} = M.objects()

    LagrangeTestKit.Config.with_config(:lagrange_model_access, %{
      Media => [routes: %{video: {Fake, []}}, objects: objects]
    })

    LagrangeTestKit.Config.with_config(:lagrange_platform, %{
      Inbound => [
        sources: %{
          "media_fake" => [module: Lagrange.ModelAccess.Media.Inbound.Fake, secret: @secret]
        }
      ]
    })

    M.engine_pubsub()

    %{store: store, project: M.project(tenant)}
  end

  defp submit(opts) do
    {latency, opts} = Keyword.pop(opts, :latency)

    if latency do
      {_store, objects} = M.objects()

      LagrangeTestKit.Config.with_config(:lagrange_model_access, %{
        Media => [routes: %{video: {Fake, []}}, objects: objects, latency: latency]
      })
    end

    {:ok, {:submitted, job}} = Media.request(:video, %{prompt: "a long take", size: 2048}, opts)
    job
  end

  defp reload(job),
    do: Ash.get!(Lagrange.ModelAccess.MediaJob, job.id, tenant: job.tenant_id, authorize?: false)

  defp signals(run_id) do
    Lagrange.Engine.RunEvent
    |> Ash.Query.filter(run_id == ^run_id and kind == :signal_received)
    |> Ash.read!(authorize?: false)
  end

  describe "model-access/FR-047/S1 -- a forged webhook changes nothing" do
    @describetag scenario: "model-access/FR-047/S1"

    test "a badly signed completion is refused, logged with the provider, and the job stays pending",
         ctx do
      job = submit(tenant_id: ctx.tenant.id, project_id: ctx.project.id)
      :ok = Fake.complete(job.job_ref)
      {body, headers} = Fake.webhook(job.job_ref, "not-the-secret")

      log =
        capture_log(fn ->
          assert {:error, :unverified} = Inbound.receive("media_fake", body, headers)
        end)

      assert log =~ "fake"
      Testing.run_effects()
      assert reload(job).status == :submitted
    end
  end

  describe "model-access/FR-047/S2 -- a duplicate webhook completes the job once" do
    @describetag scenario: "model-access/FR-047/S2"

    test "the same verified completion twice completes the job, stores its result and signals the run once",
         ctx do
      tenant = M.plan!(ctx.tenant, :pro)
      run = M.running(tenant, ctx.scope, Decimal.new(10))
      stage = M.stage(run, ctx.scope)
      job = submit(tenant_id: tenant.id, project_id: ctx.project.id, run: run, stage: stage)
      :ok = Fake.complete(job.job_ref)
      {body, headers} = Fake.webhook(job.job_ref, @secret)

      assert {:ok, :accepted} = Inbound.receive("media_fake", body, headers)
      assert {:ok, :duplicate} = Inbound.receive("media_fake", body, headers)
      Testing.run_effects()
      Testing.run_effects()

      ended = reload(job)
      assert ended.status == :succeeded and ended.asset_id
      assert Agent.get(ctx.store, &map_size/1) == 1
      assert [_one] = signals(run.id)

      assert {:ok, :unchanged} =
               Media.finish(ended, {:done, %{media_type: "video/mp4", size: 1, cost: nil}})

      assert [_still_one] = signals(run.id)
    end

    @tag subject: "model-access/FR-047/S2/webhook-unknown-job-acknowledged-ignored"
    test "a webhook for an unknown job is acknowledged and ignored" do
      {body, headers} = Fake.webhook(submit(tenant_id: Ash.UUID.generate()).job_ref, @secret)
      body = String.replace(body, ~r/"job":"[^"]+"/, ~s("job":"fake-unknown"))
      headers = List.keyreplace(headers, "x-fake-signature", 0, {"x-fake-signature", sign(body)})

      assert {:ok, :accepted} = Inbound.receive("media_fake", body, headers)
      Testing.run_effects()
    end
  end

  describe "model-access/FR-047 -- a job whose webhook does not arrive is completed by polling" do
    @describetag scenario: "model-access/FR-047/S2"

    @tag subject: "model-access/FR-047/S2/job-past-latency-completes-at-next"
    test "a job past its latency completes at the next poll, and one not yet due is left alone",
         ctx do
      due = submit(tenant_id: ctx.tenant.id, project_id: ctx.project.id, latency: -1)
      later = submit(tenant_id: ctx.tenant.id, project_id: ctx.project.id, latency: 3600)
      :ok = Fake.complete(due.job_ref)
      :ok = Fake.complete(later.job_ref)

      assert :ok =
               Ash.ActionInput.for_action(Lagrange.ModelAccess.MediaJob, :poll_overdue, %{})
               |> Ash.run_action(authorize?: false)

      assert reload(due).status == :succeeded
      assert reload(later).status == :submitted
    end
  end

  defp sign(body), do: :crypto.mac(:hmac, :sha256, @secret, body) |> Base.encode16(case: :lower)
end
