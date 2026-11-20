defmodule Lagrange.ModelAccess.EstimatedPriceTest do
  @moduledoc "`model-access/FR-072`: a call priced by estimate is told."
  use Lagrange.Platform.DataCase, async: true
  use Lagrange.ModelAccess.TestSupport.DelegatedCliCase

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.ModelAccess.Api
  alias Lagrange.ModelAccess.Cli.Invoke

  @event [:lagrange, :model_access, :price, :estimated]

  setup %{storage_path: root} do
    with_config(:lagrange_model_access, [
      {Api, api_key: nil, req_options: [plug: {Req.Test, Api}, retry: false]}
    ])

    LagrangeTestKit.Env.with_env(%{
      "OPENAI_COMPATIBLE_BASE_URL" => "http://ru.example.test/v1",
      "OPENAI_COMPATIBLE_MODEL" => "local-ru",
      "OPENAI_COMPATIBLE_JURISDICTION" => "ru",
      "OPENAI_COMPATIBLE_USD_PER_MTOK" => nil
    })

    model = "unpriced-#{System.unique_integer([:positive])}"

    Req.Test.stub(Api, fn conn ->
      Req.Test.json(conn, %{
        "id" => "chatcmpl-1",
        "model" => model,
        "choices" => [
          %{"message" => %{"role" => "assistant", "content" => "done"}, "finish_reason" => "stop"}
        ],
        "usage" => %{"prompt_tokens" => 1_000, "completion_tokens" => 1_000}
      })
    end)

    test = self()
    handler = "estimated-price-#{model}"

    :telemetry.attach(
      handler,
      @event,
      fn _event, measurements, metadata, _config ->
        if metadata.model == model, do: send(test, {:estimated, measurements, metadata})
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach(handler) end)

    workspace = Path.join(root, "workspace")
    File.mkdir_p!(workspace)

    {:ok,
     model: model,
     paths: %{storage_path: root, cwd: workspace},
     attribution: %{tenant_ref: Ash.UUID.generate(), stage_ref: "stage-1"}}
  end

  defp call(ctx) do
    assert {:ok, %{text: "done"}} =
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
  end

  @tag scenario: "model-access/FR-072/S1"
  test "two calls to one unpriced model fire the event twice and warn once", ctx do
    log =
      ExUnit.CaptureLog.capture_log(fn ->
        call(ctx)
        call(ctx)
      end)

    model = ctx.model

    for _call <- 1..2 do
      assert_received {:estimated, %{usd: usd}, %{model: ^model}}
      assert usd > 0
    end

    refute_received {:estimated, _measurements, _metadata}

    warnings = for line <- String.split(log, "\n"), line =~ model, do: line
    assert [warning] = warnings
    assert warning =~ "OPENAI_COMPATIBLE_USD_PER_MTOK"
  end
end
