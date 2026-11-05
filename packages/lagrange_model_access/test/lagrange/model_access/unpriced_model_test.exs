defmodule Lagrange.ModelAccess.UnpricedModelTest do
  @moduledoc """
  `model-access/FR-070`: a call to a model the catalog does not price is
  priced from the deployment's prices, or at the catalog's highest prices
  and marked `cost_estimated`, and its tokens are metered as counted.
  """
  use Lagrange.Platform.DataCase, async: true
  use Lagrange.ModelAccess.TestSupport.DelegatedCliCase

  # protects: model-access/FR-070 -- an unpriced model's calls still count against a budget

  @moduletag :capture_log

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.Metering
  alias Lagrange.ModelAccess.Api
  alias Lagrange.ModelAccess.Cli.Invoke

  @adapter %{
    "OPENAI_COMPATIBLE_BASE_URL" => "http://ru.example.test/v1",
    "OPENAI_COMPATIBLE_MODEL" => "local-ru",
    "OPENAI_COMPATIBLE_JURISDICTION" => "ru"
  }

  @million 1_000_000

  setup %{storage_path: root} do
    with_config(:lagrange_model_access, [
      {Api, api_key: nil, req_options: [plug: {Req.Test, Api}, retry: false]}
    ])

    workspace = Path.join(root, "workspace")
    File.mkdir_p!(workspace)

    Req.Test.stub(Api, fn conn ->
      Req.Test.json(conn, %{
        "id" => "chatcmpl-1",
        "model" => "local-ru",
        "choices" => [
          %{"message" => %{"role" => "assistant", "content" => "done"}, "finish_reason" => "stop"}
        ],
        "usage" => %{"prompt_tokens" => @million, "completion_tokens" => @million}
      })
    end)

    {:ok,
     paths: %{storage_path: root, cwd: workspace},
     attribution: %{tenant_ref: Ash.UUID.generate(), stage_ref: "stage-1"}}
  end

  defp call(ctx) do
    assert {:ok, %{text: "done", events: events}} =
             Invoke.invoke_metered(
               Api,
               "Summarise the counterparty.",
               ctx.paths,
               [
                 backend: :api,
                 provider: :openai_compatible,
                 model: "openai-compatible",
                 system: ["You summarise."]
               ],
               ctx.attribution
             )

    raws = Enum.map(events, &Wire.raw/1)
    assert [turn] = for(%{"type" => "assistant", "message" => m} <- raws, do: m)
    {turn, Wire.raw_result(events)}
  end

  @tag scenario: "model-access/FR-070/S1"
  test "a price the deployment sets prices the adapter's call and is not an estimate", ctx do
    LagrangeTestKit.Env.with_env(Map.put(@adapter, "OPENAI_COMPATIBLE_USD_PER_MTOK", "0.5,1.5"))

    {turn, result} = call(ctx)

    assert turn["cost_usd"] == 2.0
    refute turn["cost_estimated"]
    assert result["total_cost_usd"] == 2.0
  end

  @tag scenario: "model-access/FR-070/S2"
  test "with no price set, the call costs the catalog's highest prices and is marked estimated",
       ctx do
    LagrangeTestKit.Env.with_env(Map.put(@adapter, "OPENAI_COMPATIBLE_USD_PER_MTOK", nil))

    {turn, result} = call(ctx)

    # The catalog's dearest input (4) and output (20) per million tokens.
    assert turn["cost_usd"] == 24.0
    assert turn["cost_estimated"] == true
    assert result["total_cost_usd"] == 24.0

    assert :ok = Lagrange.Platform.Test.settle()

    units =
      Metering.list_consumption!(
        authorize?: false,
        query: [filter: [tenant_ref: ctx.attribution.tenant_ref]]
      )
      |> Map.new(&{&1.unit, &1})

    assert Decimal.equal?(units.input_tokens.quantity, @million)
    assert Decimal.equal?(units.output_tokens.quantity, @million)
    assert Decimal.equal?(units.requests.amount, 24)
    assert units.requests.measurement_detail =~ "estimated"
  end
end
