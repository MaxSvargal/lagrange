defmodule Lagrange.Promoted.GenerateMediaThroughModelAccess.MediaGatewayTest do
  @moduledoc """
  Promoted out of the archived change generate-media-through-model-access.

  `model-access/FR-046/S1` -- an unconfigured modality is not offered.
  `model-access/FR-046/S2` -- images keep their behaviour through the gateway.
  `model-access/FR-046/S3` -- a request names its operation.
  `model-access/FR-048/S1` -- a large result streams into an asset.
  `model-access/FR-049/S1` -- a failed job releases its reservation.
  """
  # Sync: node_global -- the fake provider keeps one named job table per node
  use Lagrange.Engine.Test.DataCase, async: false

  require Ash.Query

  alias Lagrange.ModelAccess.Media
  alias Lagrange.ModelAccess.TestSupport.Media, as: M
  alias LagrangeMedia.Providers.Fake

  @fake {Fake, []}

  @moduletag given: [:tenant, :scope]
  setup %{tenant: tenant} do
    %{project: M.project(tenant)}
  end

  defp media(config),
    do: LagrangeTestKit.Config.with_config(:lagrange_model_access, %{Media => config})

  defp jobs(tenant_id) do
    Lagrange.ModelAccess.MediaJob
    |> Ash.Query.set_tenant(tenant_id)
    |> Ash.read!(authorize?: false)
  end

  describe "model-access/FR-046/S1 -- an unconfigured modality is not offered" do
    @describetag scenario: "model-access/FR-046/S1"

    @tag :platform_ports
    test "with image configured and video not, only the image tool is offered", ctx do
      M.credential("contract-gemini-key")

      assert "generate_image" in Media.tools()
      refute "generate_video" in Media.tools()

      video = Media.availability(:video)
      refute video.available?
      assert video.detail == "Video is not configured on this deployment."

      assert {:error, :not_configured} =
               Media.request(:video, %{prompt: "a lighthouse"}, tenant_id: ctx.tenant.id)

      assert jobs(ctx.tenant.id) == []
    end

    @tag subject: "model-access/FR-046/S1/routed-provider-without-credential-reported-name"
    test "a routed provider without its credential is reported by name before a job" do
      M.credential(nil)

      assert %{available?: false, backend: :image_generation, reason: :unauthenticated} =
               Media.availability(:image)

      assert {:error, :not_configured} =
               Media.request(:image, %{prompt: "a lighthouse"}, tenant_id: Ash.UUID.generate())
    end
  end

  describe "model-access/FR-046/S2 -- images keep their behaviour through the gateway" do
    @describetag scenario: "model-access/FR-046/S2"

    test "an image is made, metered and kept as before, and recorded as a job", ctx do
      M.credential("contract-gemini-key")
      M.model!()
      {_store, objects} = M.objects()
      M.stub(M.reply())

      assert {:ok, %{asset: asset, media_type: "image/png", notes: []}} =
               Lagrange.ModelAccess.Images.generate("a lemon tart",
                 tenant_id: ctx.tenant.id,
                 project_id: ctx.project.id,
                 objects: objects
               )

      assert asset.origin == :generated and asset.prompt == "a lemon tart"
      assert_received {:gemini, _path, _body}

      assert [%{provider: "gemini", modality: :image, status: :succeeded}] = jobs(ctx.tenant.id)
    end

    @tag subject: "model-access/FR-046/S2/refusal-reaches-caller-before"
    test "a refusal reaches the caller as before", ctx do
      M.credential("contract-gemini-key")
      M.model!()
      M.stub(M.blocked())

      assert {:error, {:declined, _sentence}} =
               Lagrange.ModelAccess.Images.generate("a lemon tart",
                 tenant_id: ctx.tenant.id,
                 project_id: ctx.project.id
               )
    end
  end

  describe "model-access/FR-046/S3 -- a request names its operation" do
    @describetag scenario: "model-access/FR-046/S3"

    test "an undeclared operation is refused before it is sent" do
      M.credential("contract-gemini-key")
      M.stub(M.reply())

      assert {:error, {:unsupported, :image, :remove_background}} =
               Media.request(:image, %{operation: :remove_background, prompt: "x"},
                 tenant_id: Ash.UUID.generate()
               )

      refute_received {:gemini, _path, _body}
    end

    @tag subject: "model-access/FR-046/S3/transcription-returns-word-timings"
    test "a transcription returns word timings", ctx do
      {_store, objects} = M.objects()
      media(routes: %{transcription: @fake})

      assert {:ok, %{result: %{words: words}, asset: asset}} =
               Media.request(:transcription, %{fake: :at_once, transcript: "hello there"},
                 tenant_id: ctx.tenant.id,
                 project_id: ctx.project.id,
                 objects: objects
               )

      assert [%{word: "hello", start: +0.0}, %{word: "there", start: 0.5}] = words
      assert asset.state == :stored
    end
  end

  describe "model-access/FR-048/S1 -- a large result streams into an asset" do
    @describetag scenario: "model-access/FR-048/S1"

    @size 500 * 1024 * 1024
    @bound 128 * 1024 * 1024

    test "a 500 MB result is stored as the tenant's asset, recording the job, in bounded memory",
         ctx do
      test = self()
      M.asset_ceiling()
      media(routes: %{video: @fake}, objects: [transport: counting(test)])

      {:ok, {:submitted, job}} =
        Media.request(:video, %{prompt: "a long take", size: @size},
          tenant_id: ctx.tenant.id,
          project_id: ctx.project.id
        )

      :ok = Fake.complete(job.job_ref)
      :erlang.garbage_collect()
      before = held()

      assert {:ok, ended} = Media.poll(job)

      assert ended.status == :succeeded

      asset =
        Ash.get!(Lagrange.Assets.Asset, ended.asset_id, tenant: ctx.tenant.id, authorize?: false)

      assert asset.byte_size == @size and asset.tenant_id == ctx.tenant.id
      assert asset.state == :stored

      peaks = collect_peaks([])
      assert Enum.sum(Enum.map(peaks, &elem(&1, 0))) == @size
      assert Enum.max(Enum.map(peaks, &elem(&1, 1))) - before < @bound
    end
  end

  describe "model-access/FR-049/S1 -- a failed job releases its reservation" do
    @describetag scenario: "model-access/FR-049/S1"

    test "a video job the provider fails without charge releases the reservation and meters nothing",
         ctx do
      M.engine_pubsub()
      media(routes: %{video: @fake}, rates: %{{"fake", :seconds} => "0.10"})
      tenant = M.plan!(ctx.tenant, :pro)
      run = M.running(tenant, ctx.scope, Decimal.new(10))
      stage = M.stage(run, ctx.scope)

      {:ok, {:submitted, job}} =
        Media.request(:video, %{prompt: "a long take", seconds: 6},
          tenant_id: tenant.id,
          run: run,
          stage: stage
        )

      assert job.estimate == 600_000
      assert Decimal.equal?(M.reload(run).reserved_usd, Decimal.new("0.6"))

      :ok = Fake.fail(job.job_ref, :rejected)
      assert {:ok, %{status: :failed, cost: 0}} = Media.poll(job)

      run = M.reload(run)
      assert Decimal.equal?(run.reserved_usd, 0)
      assert Decimal.equal?(run.spent_usd, 0)

      Lagrange.Platform.Test.settle()

      assert Lagrange.Metering.ConsumptionRecord
             |> Ash.Query.filter(run_ref == ^to_string(run.id))
             |> Ash.read!(authorize?: false) == []
    end
  end

  defp counting(test) do
    fn
      %{method: :post, params: [{"uploads", ""}]} ->
        {:ok, %{status: 200, headers: %{}, body: "<UploadId>media-upload</UploadId>"}}

      %{method: :put, body: body} ->
        send(test, {:part, byte_size(body), held()})
        {:ok, %{status: 200, headers: %{"etag" => "etag"}, body: ""}}

      %{method: :post} ->
        {:ok, %{status: 200, headers: %{}, body: "<CompleteMultipartUploadResult/>"}}

      %{method: :delete} ->
        {:ok, %{status: 204, headers: %{}, body: ""}}
    end
  end

  # What the streaming process holds: its heap and each binary it references, once.
  defp held do
    {:memory, memory} = Process.info(self(), :memory)
    {:binary, binaries} = Process.info(self(), :binary)
    memory + Enum.sum(for {_id, size, _refs} <- Enum.uniq_by(binaries, &elem(&1, 0)), do: size)
  end

  defp collect_peaks(acc) do
    receive do
      {:part, size, memory} -> collect_peaks([{size, memory} | acc])
    after
      0 -> acc
    end
  end
end
