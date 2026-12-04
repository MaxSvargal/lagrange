defmodule Lagrange.Contract.FilterMediaProviders.ProviderFilterTest do
  @moduledoc """
  `model-access/FR-057` and `model-access/FR-046/S4`: a filter named by the
  release chooses among a modality's listed providers, before anything is
  estimated, reserved or sent.
  """
  # Sync: app_env -- the gateway's routes and filter are the node's config.
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.ModelAccess.Media
  alias Lagrange.ModelAccess.TestSupport.Media, as: M
  alias LagrangeMedia.Providers.Fake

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

  defmodule RefuseFirst do
    @moduledoc false
    def permit?("first", _facts), do: false
    def permit?(_provider, _facts), do: true
  end

  defmodule RefuseAll do
    @moduledoc false
    def permit?(_provider, _facts), do: false
  end

  defmodule Raises do
    @moduledoc false
    def permit?(_provider, _facts), do: raise("the filter's list did not load")
  end

  defmodule RefuseFirstPersonal do
    @moduledoc false
    def permit?("first", %{data_class: :personal}), do: false
    def permit?(_provider, _facts), do: true
  end

  defmodule RefuseVideo do
    @moduledoc false
    def permit?(_provider, %{modality: :video}), do: false
    def permit?(_provider, _facts), do: true
  end

  @both [{First, []}, {Second, []}]

  @moduletag given: [:tenant, :scope]
  setup %{tenant: tenant} do
    %{project: M.project(tenant)}
  end

  defp media(config),
    do: LagrangeTestKit.Config.with_config(:lagrange_model_access, %{Media => config})

  defp video(ctx, opts \\ []) do
    Media.request(
      :video,
      %{prompt: "a lighthouse"},
      Keyword.merge([tenant_id: ctx.tenant.id, project_id: ctx.project.id], opts)
    )
  end

  describe "model-access/FR-057/S1 -- a refused provider is passed over" do
    @describetag scenario: "model-access/FR-057/S1"

    test "the second listed provider takes the job and the first receives nothing", ctx do
      media(routes: %{video: @both}, filter: RefuseFirst)

      assert {:ok, {:submitted, job}} = video(ctx)
      assert job.provider == "second"
      assert_received {:submitted, "second", _request}
      refute_received {:submitted, "first", _request}
    end
  end

  describe "model-access/FR-057/S2 -- no provider left" do
    @describetag scenario: "model-access/FR-057/S2"

    test "the caller gets the unavailable sentence and the run reserves nothing", ctx do
      M.engine_pubsub()

      media(
        routes: %{video: @both},
        filter: RefuseAll,
        rates: %{{"first", :seconds} => "0.10", {"second", :seconds} => "0.10"}
      )

      tenant = M.plan!(ctx.tenant, :pro)
      run = M.running(tenant, ctx.scope, Decimal.new(10))
      stage = M.stage(run, ctx.scope)

      assert {:error, :not_configured} = video(ctx, tenant_id: tenant.id, run: run, stage: stage)
      assert Media.availability(:video).detail == Media.sentence(:video)

      refute_received {:submitted, _id, _request}
      assert Decimal.equal?(M.reload(run).reserved_usd, 0)
    end
  end

  describe "model-access/FR-057/S3 -- a filter that raises sends nothing" do
    @describetag scenario: "model-access/FR-057/S3"

    test "a raise refuses the only listed provider", ctx do
      media(routes: %{video: [{First, []}]}, filter: Raises)

      assert {:error, :not_configured} = video(ctx)
      refute Media.available?(:video)
      assert Media.availability(:video).detail == Media.sentence(:video)
      refute_received {:submitted, _id, _request}
    end
  end

  describe "model-access/FR-057/S4 -- the data class decides" do
    @describetag scenario: "model-access/FR-057/S4"

    test "a personal request goes to second, one with no class goes to first", ctx do
      media(routes: %{video: @both}, filter: RefuseFirstPersonal)

      assert {:ok, {:submitted, personal}} = video(ctx, data_class: :personal)
      assert {:ok, {:submitted, unclassed}} = video(ctx)

      assert personal.provider == "second"
      assert unclassed.provider == "first"
    end
  end

  describe "model-access/FR-057/S5 -- no filter behaves as today" do
    @describetag scenario: "model-access/FR-057/S5"

    test "one binding and no filter routes to that binding", ctx do
      media(routes: %{video: {Fake, []}})

      assert {:ok, {:submitted, job}} = video(ctx)
      assert job.provider == "fake"
      assert Media.available?(:video)
      assert "generate_video" in Media.tools()
    end

    @tag subject: "model-access/FR-057/S5/list-without-filter-takes-first"
    test "a list with no filter takes its first configured provider", ctx do
      media(routes: %{video: @both})

      assert {:ok, {:submitted, job}} = video(ctx)
      assert job.provider == "first"
      assert Media.provider("second") == {Second, []}
    end
  end

  describe "model-access/FR-046/S4 -- a modality the filter closes is not offered" do
    @describetag scenario: "model-access/FR-046/S4"

    test "image is offered and video is not", ctx do
      media(routes: %{image: [{First, []}], video: @both}, filter: RefuseVideo)

      assert "generate_image" in Media.tools()
      refute "generate_video" in Media.tools()
      assert {:error, :not_configured} = video(ctx)
    end
  end
end
