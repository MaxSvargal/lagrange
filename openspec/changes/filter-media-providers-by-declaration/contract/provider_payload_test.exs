defmodule Lagrange.Contract.FilterMediaProviders.ProviderPayloadTest do
  @moduledoc """
  `model-access/FR-058`: a provider receives its request and opaque input
  URLs, never the tenant; operators hear once per node what a filter left
  out, and a provider refused outright warns at boot without stopping it.
  """
  # Sync: app_env -- the gateway's routes, filter and left-out record are node-wide.
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Assets
  alias Lagrange.ModelAccess.Media
  alias Lagrange.ModelAccess.TestSupport.Media, as: M
  alias Lagrange.Platform.Application, as: Platform
  alias Lagrange.Storage.Objects
  alias LagrangeMedia.Providers.Fake

  @event [:lagrange, :model_access, :media, :provider_left_out]

  defmodule Sent do
    @moduledoc false
    def submit(id, request, opts) do
      send(self(), {:submitted, id, request})
      Fake.submit(request, opts)
    end
  end

  defmodule First do
    @moduledoc false
    def id, do: "first"
    defdelegate operations, to: Fake
    defdelegate estimate(request, opts), to: Fake
    defdelegate status(ref, opts), to: Fake
    defdelegate fetch_result(result, opts), to: Fake
    def submit(request, opts), do: Sent.submit(id(), request, opts)
  end

  defmodule Second do
    @moduledoc false
    def id, do: "second"
    defdelegate operations, to: Fake
    defdelegate estimate(request, opts), to: Fake
    defdelegate status(ref, opts), to: Fake
    defdelegate fetch_result(result, opts), to: Fake
    def submit(request, opts), do: Sent.submit(id(), request, opts)
  end

  defmodule RefuseFirstPersonal do
    @moduledoc false
    def permit?("first", %{data_class: :personal}), do: false
    def permit?(_provider, _facts), do: true
  end

  defmodule RefuseFirst do
    @moduledoc false
    def permit?("first", _facts), do: false
    def permit?(_provider, _facts), do: true
  end

  @moduletag given: [:tenant, :scope]
  setup %{tenant: tenant} do
    :persistent_term.erase({Media, :left_out, "first", :video})
    on_exit(fn -> :persistent_term.erase({Media, :left_out, "first", :video}) end)
    %{project: M.project(tenant)}
  end

  defp media(config),
    do: LagrangeTestKit.Config.with_config(:lagrange_model_access, %{Media => config})

  describe "model-access/FR-058/S1 -- nothing in the request names the tenant" do
    @describetag scenario: "model-access/FR-058/S1"

    test "the stored request holds no tenant or run id, and its URL reads the input", ctx do
      M.engine_pubsub()
      media(routes: %{video: [{First, []}]})
      tenant = M.plan!(ctx.tenant, :pro)
      run = M.running(tenant, ctx.scope, Decimal.new(10))
      stage = M.stage(run, ctx.scope)

      {:ok, asset} =
        Assets.store_upload(ctx.project.id, "still.txt", "bytes of the still", scope: ctx.scope)

      on_exit(fn -> Objects.delete(asset.key) end)

      assert {:ok, {:submitted, _job}} =
               Media.request(:video, %{prompt: "a lighthouse", inputs: [asset.id]},
                 tenant_id: tenant.id,
                 project_id: ctx.project.id,
                 scope: ctx.scope,
                 run: run,
                 stage: stage
               )

      assert_received {:submitted, "first", request}
      text = inspect(request, limit: :infinity, printable_limit: :infinity)

      refute text =~ tenant.id
      refute text =~ run.id
      refute text =~ asset.id

      assert [url] = request.input_urls
      refute url =~ tenant.id
      response = Req.get!(url, retry: false, decode_body: false)
      assert response.status == 200
      assert response.body == "bytes of the still"
    end
  end

  describe "model-access/FR-058/S2 -- operators are told once" do
    @describetag scenario: "model-access/FR-058/S2"

    test "three refused requests raise one event and all reach the allowed provider", ctx do
      test = self()
      handler = "provider-left-out-#{System.unique_integer([:positive])}"

      :telemetry.attach(
        handler,
        @event,
        fn _event, _measure, meta, _config ->
          send(test, {:left_out, meta})
        end,
        nil
      )

      on_exit(fn -> :telemetry.detach(handler) end)
      media(routes: %{video: [{First, []}, {Second, []}]}, filter: RefuseFirstPersonal)

      for _ <- 1..3 do
        assert {:ok, {:submitted, job}} =
                 Media.request(:video, %{prompt: "a lighthouse"},
                   tenant_id: ctx.tenant.id,
                   project_id: ctx.project.id,
                   data_class: :personal
                 )

        assert job.provider == "second"
      end

      assert_received {:left_out, %{provider: "first", modality: :video} = meta}
      refute Map.has_key?(meta, :tenant_id)
      refute_received {:left_out, _meta}
      refute_received {:submitted, "first", _request}
    end
  end

  describe "model-access/FR-058/S3 -- an outright refusal warns at boot and still boots" do
    @describetag scenario: "model-access/FR-058/S3"

    setup do
      LagrangeTestKit.Config.with_config(:lagrange_engine, %{
        Lagrange.Engine.Roles.Model =>
          Keyword.put(
            Lagrange.Engine.Config.of(Lagrange.Engine.Roles.Model),
            :verify_at_boot?,
            false
          )
      })
    end

    test "the boot results warn naming the provider and modality, and the release starts" do
      media(routes: %{video: [{First, []}, {Second, []}]}, filter: RefuseFirst)

      assert [line] =
               Platform.diagnose()
               |> Enum.map(&Platform.line/1)
               |> Enum.filter(&(&1 =~ "first for video"))

      assert line =~ ~r/^warn /
      refute Enum.any?(Platform.diagnose(), &(&1.status == :fail and &1.check == "media_filter"))

      log = ExUnit.CaptureLog.capture_log(fn -> assert [] = Lagrange.Platform.verify() end)
      assert log =~ "first for video"
    end
  end
end
